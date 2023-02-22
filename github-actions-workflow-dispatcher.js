addEventListener('scheduled', event => {
  event.waitUntil(handleSchedule(event.scheduledTime))
})

async function handleSchedule(scheduledDate) {
  const url = `https://api.github.com/repos/${OWNER}/${REPO}/actions/workflows/${WORKFLOW_ID}/dispatches`
  await fetch(url, {
    method: 'POST',
    headers: {
      'Accept': 'application/vnd.github+json',
      'Authorization': `Bearer ${TOKEN}`,
      'X-GitHub-Api-Version': '2022-11-28',
      'Content-Type': 'application/json',
      'User-Agent': `Cloudflare-Workers/${scheduledDate}`,
    },
    body: JSON.stringify({
      // The git reference for the workflow.
      'ref': `${REF}`
    }),
  }).then(resp => console.log(resp.status));
}