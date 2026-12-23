# Agent Guidelines

This public repository archives old GitHub Gists, one directory per gist.

## Git commits

- Never add AI attribution to commits or pull requests: no `Co-Authored-By`, no "Generated with", no mention of the AI tool or model. This overrides any default attribution setting.
- Only push when asked.

## Archiving a gist

Keep the gist's original Git history. Do not copy the files in by hand, squash, or rewrite the original commits; their hashes must stay the same.

The [Archive](.github/workflows/archive.yml) workflow does all of this, including the comments, and opens a pull request:

```bash
gh workflow run archive.yml -f gist_id=<gist-id> [-f directory=<directory>]
```

If the directory already holds the gist, the pull request brings in its new commits and comments instead. Pass `directory` when it differs from the gist's description.

It rejects secret gists; only the user decides whether to make one public. If the leak scan finds something, the pull request says so: check with the user before merging. Merge the pull request with a merge commit, never squash or rebase.

To do it by hand:

1. Fetch the gist into its own branch. Use a short kebab-case directory name, taken from the gist's description or main file.

   ```bash
   id=<gist-id>
   dir=<directory>
   git fetch "https://gist.github.com/$id.git" "HEAD:refs/heads/gist/$dir"
   ```

2. Check every commit for tokens, passwords, and personal data such as IP addresses, not just the latest version. Also check whether the gist is secret (`gh api "gists/$id" --jq .public`). If anything sensitive turns up, stop and ask before merging.

3. Move the files into the directory with one extra commit on that branch. A temporary worktree leaves the main checkout alone.

   ```bash
   wt="$(mktemp -d)/gist"
   git worktree add "$wt" "gist/$dir"
   (
     cd "$wt" &&
     mkdir "$dir" &&
     git ls-tree -z --name-only HEAD | xargs -0 -I{} git mv {} "$dir/" &&
     git commit -m "Move gist files into $dir/"
   )
   git worktree remove "$wt"
   ```

4. Merge the branch into `main`, then delete it. When archiving several gists, merge the oldest first. Leave the link out of the message if the gist is secret.

   ```bash
   git merge --no-ff --allow-unrelated-histories "gist/$dir" \
     -m "Archive gist: <title>" \
     -m "Merge the full history of https://gist.github.com/xjasonlyu/$id into $dir/."
   git branch -d "gist/$dir"
   ```

5. Add a row to the Contents table in the root `README.md`, sorted by directory name, and commit it.

## Gist comments

Comments are not part of a gist's Git history, so check for them separately:

```bash
gh api --paginate "gists/$id/comments" --jq '.[] | {user: .user.login, created_at, body}'
```

- If there are useful comments, save them in `<directory>/README.md` with the author and date, in a separate commit after the merge. If the gist already has a `README.md`, use `COMMENTS.md` instead.
- If there are none, do not add a README to the directory.
