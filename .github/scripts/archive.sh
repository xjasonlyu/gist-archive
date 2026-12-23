#!/usr/bin/env bash
#
# Archive a gist on a local gist/<directory> branch, keeping its original commits.
# If the directory already holds this gist, bring in what is new instead.
# Run by .github/workflows/archive.yml, which then pushes the branch.
set -euo pipefail
export LC_ALL=C

fail() {
  echo "::error::$*"
  exit 1
}

input() {
  jq -r --arg name "$1" '.inputs[$name] // "" | tostring' "$GITHUB_EVENT_PATH"
}

# Save a gist API response to a file. The request is anonymous because the
# workflow's GITHUB_TOKEN is not allowed to read gists, not even public ones.
get_gist() {
  local status
  status="$(curl -sS --retry 3 -o "$2" -w '%{http_code}' "https://api.github.com/gists/$1")" ||
    fail "Could not reach the GitHub API."
  case "$status" in
    200) ;;
    403 | 429) fail "GitHub refused to return the gist (HTTP $status), probably because of the rate limit for anonymous requests. Run again later." ;;
    404) fail "There is no gist with this ID." ;;
    *) fail "Could not read the gist (HTTP $status)." ;;
  esac
}

tmp="${RUNNER_TEMP:-$(mktemp -d)}"

# Accept an ID or any gist URL.
id="$(input gist_id | tr -d '[:space:]')"
id="${id%%[#?]*}"
id="${id%/}"
id="${id##*/}"
id="${id%.git}"
[[ "$id" =~ ^[0-9a-f]+$ ]] || fail "The input is not a gist ID or URL."
echo "::add-mask::$id"

# --- Metadata ---

gist="$tmp/gist.json"
comments="$tmp/comments.json"
get_gist "$id" "$gist"

# Comments come in pages of up to 100.
echo '[]' > "$comments"
page=0
while ((page * 100 == $(jq length "$comments"))); do
  page=$((page + 1))
  get_gist "$id/comments?per_page=100&page=$page" "$tmp/page.json"
  jq -s add "$comments" "$tmp/page.json" > "$tmp/all.json"
  mv "$tmp/all.json" "$comments"
done

[[ "$(jq -r '.owner.login // ""' "$gist")" == "$GITHUB_REPOSITORY_OWNER" ]] ||
  fail "This gist does not belong to $GITHUB_REPOSITORY_OWNER."

# This repository is public, and closing a pull request does not unpublish it.
[[ "$(jq -r .public "$gist")" == true ]] ||
  fail "This gist is secret. Review it and make it public first."

# The title is the description, or the first file name if there is none.
title="$(jq -r '
  (.description // "" | gsub("\\s+"; " ") | sub("^ "; "") | sub(" $"; "")) as $description
  | if $description != "" then $description else (.files | keys_unsorted[0]) end
' "$gist")"

# A name with non-ASCII letters (such as Chinese) cannot become a useful slug,
# so fall back from the description to the first file name.
dir="$(input directory)"
if [[ -z "$dir" ]]; then
  dir="$(jq -r '
    def slug:
      if gsub("[\\x00-\\x7F]"; "") | test("[\\p{L}\\p{N}]") then ""
      else ascii_downcase | gsub("[^a-z0-9]+"; "-") | sub("^-"; "") | sub("-$"; "")
      end;
    [(.description // ""), (.files | keys_unsorted[0] | sub("(?<=.)\\.[^.]+$"; ""))]
    | map(slug) | map(select(. != "")) | first // ""
  ' "$gist")"
fi
[[ "$dir" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] ||
  fail "No usable directory name. Run again with a lowercase, hyphenated 'directory'."

branch="gist/$dir"
if git ls-remote --exit-code --heads origin "refs/heads/$branch" > /dev/null; then
  fail "The branch $branch already exists. Merge or delete it first."
fi

# --- History ---

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

base="$(git rev-parse HEAD)"
git fetch --quiet --no-tags "https://gist.github.com/$id.git" HEAD
head="$(git rev-parse FETCH_HEAD)"
archived="$(git merge-base "$base" "$head" || true)" # The last archived gist commit
source="https://gist.github.com/$GITHUB_REPOSITORY_OWNER/$id"
git switch --quiet -c "$branch"

if [[ ! -e "$dir" ]]; then
  [[ -z "$archived" ]] ||
    fail "This gist is already archived in another directory. Run again with that 'directory' to update it."
  update=false
  pr_title="Archive gist: $title"

  # Add one commit on top of the gist that moves its whole tree into the directory.
  tree="$(printf '040000 tree %s\t%s\n' "$(git rev-parse "$head^{tree}")" "$dir" | git mktree)"
  moved="$(git commit-tree "$tree" -p "$head" -m "Move gist files into $dir/")"
  git merge --quiet --no-ff --allow-unrelated-histories "$moved" \
    -m "$pr_title" \
    -m "Merge the full history of $source into $dir/."
else
  # Never mix two gists, or bring back history that was left out on purpose.
  [[ -n "$archived" ]] ||
    fail "$dir/ exists, but does not contain the history of this gist. Run again with another 'directory'."
  same_gist=false
  while IFS= read -r -d '' file; do
    [[ ! -e "$dir/$file" ]] || same_gist=true
  done < <(git ls-tree --name-only -z "$archived")
  [[ "$same_gist" == true ]] ||
    fail "$dir/ holds something else. Run again with the 'directory' this gist is archived in."
  update=true
  pr_title="Update gist: $title"

  # Merge the new commits as if the gist lived in the directory. This keeps
  # changes made in this repository, and conflicts if the gist changed them too.
  if [[ "$archived" != "$head" ]]; then
    git merge --quiet --no-ff -X subtree="$dir" "$head" \
      -m "$pr_title" \
      -m "Merge the new commits of $source into $dir/." ||
      fail "The new commits conflict with changes made in $dir/. Merge them by hand."
  fi
fi

# --- Comments ---

comment_count="$(jq length "$comments")"
if ((comment_count > 0)); then
  comments_file=README.md
  if grep -qi '^readme' <<< "$(git ls-tree --name-only "$head")"; then
    comments_file=COMMENTS.md
  fi
  if git cat-file -e "$head:$comments_file" 2> /dev/null; then
    fail "The gist has its own $comments_file, so its comments have nowhere to go."
  fi
  readme="$dir/$comments_file"
  {
    # Keep whatever stands above the comments in an existing file.
    if [[ -e "$readme" ]]; then
      awk '/^## Comments$/ { found = 1; exit } { print } END { if (!found) print "" }' "$readme"
    else
      printf '# %s\n\n' "$title"
    fi
    echo "## Comments"
    # Links to the files of this gist become relative links.
    jq -r --arg source "$source" --slurpfile gist "$gist" '
      ($gist[0].files | keys | sort_by(-length) | map({
        file: .,
        url: "\($source)#file-\(ascii_downcase | gsub("[^a-z0-9_]+"; "-"))"
      })) as $links |
      .[] |
        "\n**\(.user.login // "ghost")**, \(.created_at[:10]):\n",
        (reduce $links[] as $link (.body; split($link.url) | join($link.file))
          | gsub("\r"; "") | sub("\\s+$"; "") | split("\n")[]
          | if . == "" then ">" else "> \(.)" end)
    ' "$comments"
  } > "$tmp/comments.md"
  cat "$tmp/comments.md" > "$readme"
  git add -- "$readme"
  git diff --cached --quiet || git commit --quiet -m "Save gist comments for $dir"
fi

# --- Contents table ---

# An existing row stays as it is, since its description may be hand-written.
row="| [$dir]($dir) | ${title//|/\\|} |"
DIR="$dir" ROW="$row" awk '
  /^\| \[/ {
    name = $0
    sub(/^\| \[/, "", name)
    sub(/\].*/, "", name)
    if (name == ENVIRON["DIR"]) done = 1
    if (!done && name > ENVIRON["DIR"]) { print ENVIRON["ROW"]; done = 1 }
    in_table = 1
    print
    next
  }
  in_table && !done { print ENVIRON["ROW"]; done = 1 }
  { print }
  END {
    if (in_table && !done) { print ENVIRON["ROW"]; done = 1 }
    exit !done
  }
' README.md > "$tmp/README.md" || fail "Could not find the Contents table in README.md."
cat "$tmp/README.md" > README.md
git add README.md
git diff --cached --quiet || git commit --quiet -m "Add $dir to README contents"

if [[ "$(git rev-parse HEAD)" == "$base" ]]; then
  echo "::notice::$dir/ is already up to date."
  exit 0
fi

# --- Leak scan ---

# Scan every new commit. Leaks (exit code 2) only add a warning to the pull
# request, since the gist is already public. Values are redacted in the log.
leaks=false
status=0
gitleaks git --no-banner --redact --verbose --ignore-gitleaks-allow --exit-code 2 \
  --log-opts="$base..HEAD" . || status=$?
if ((status == 2)); then
  leaks=true
elif ((status != 0)); then
  fail "The leak scan could not run."
fi

# Files that contain a public IPv4 address in any new version. Only a hint.
# shellcheck disable=SC2016
ips="$(
  git rev-list "$head" --not "$base" | xargs -I{} git grep -IowE '([0-9]{1,3}\.){3}[0-9]{1,3}' {} -- |
    cut -d: -f2- |
    grep -vE ':(0|10|127|255|169\.254|192\.168|172\.(1[6-9]|2[0-9]|3[01]))\.[0-9.]+$' |
    sed 's/:[^:]*$//' | sort -u | sed 's/.*/`&`/' | paste -sd, - | sed 's/,/, /g'
)" || true

# --- Pull request ---

body="$tmp/body.md"
{
  if [[ "$leaks" == true ]]; then
    echo "> [!CAUTION]"
    echo "> The leak scan found possible secrets. See the [workflow log]($GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID) before merging, and revoke any that are real."
    echo
  fi
  if [[ "$update" == true ]]; then
    echo "Update \`$dir/\` with what is new in $source."
  else
    echo "Archive $source into \`$dir/\`, with its original commits."
  fi
  echo
  echo "- Files:"
  git ls-tree --name-only -z "$head" | while IFS= read -r -d '' file; do
    echo "  - \`$file\`"
  done
  echo "- New gist commits: $(git rev-list --count "$head" --not "$base")"
  echo "- Comments: $comment_count${readme:+, saved in \`$readme\`}"
  echo "- Files with public IP addresses in some new version: ${ips:-none found}"
  echo
  echo "Before merging, check every commit for personal data, drop comments that are not useful, and edit the description in the root \`README.md\` if needed."
  if [[ "$update" == true && -n "${readme:-}" ]]; then
    echo "All comments are written again, so also check that no manual edits to them are lost."
  fi
  echo
  echo "> [!IMPORTANT]"
  echo "> Use **Create a merge commit**. Squash and rebase would discard the original gist commits."
} > "$body"

{
  echo "branch=$branch"
  echo "title=$pr_title"
  echo "body_file=$body"
} >> "$GITHUB_OUTPUT"
