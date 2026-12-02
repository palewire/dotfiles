---
name: pr-review-replies
description: Respond to every review comment on a pull request, then resolve each thread. Use when the user asks to address, answer, or handle PR review feedback, or when a PR has unresolved review comments. Also fixes failing CI first.
---

# PR review replies

Ben's rule: every review comment gets a reply, and every thread gets resolved so nothing lingers. Replies explain what was done and why, in plain language with no jargon. Always use the `gh` CLI as the `palewire` user.

## Steps

1. **Find the PR.** Use the number the user gave, or `gh pr view --json number,url,headRefName`. Get the repo with `gh repo view --json nameWithOwner`.

2. **Fix CI first if it is red.** Run `gh pr checks <pr>`. Ignore the Snyk and WIP checks completely. For any other failure, fix it on the PR branch before replying. For a big pile of logs, hand the diagnosis to the `ci-triager` subagent.

3. **List unresolved threads.** Use GraphQL, since it is the only way to see thread status:

   ```bash
   gh api graphql -f query='
   query($owner:String!,$repo:String!,$pr:Int!){
     repository(owner:$owner,name:$repo){
       pullRequest(number:$pr){
         reviewThreads(first:100){
           nodes{
             id isResolved isOutdated path line
             comments(first:20){nodes{databaseId author{login} body url}}
           }
         }
       }
     }
   }' -F owner=OWNER -F repo=REPO -F pr=NUMBER
   ```

   Also check top-level review comments and conversation comments with `gh pr view <pr> --comments`, since those are not threads and cannot be "resolved", but still deserve a reply.

4. **Handle each unresolved thread.** Read the comment and the code it points at. Then do one of:
   - **Make the change** on the PR branch, commit it, and push.
   - **Decline politely** with a clear reason, if the suggestion is wrong or out of scope.
   - **Ask a question back** if the request is unclear. Do not resolve a thread that is waiting on an answer.

   Several independent threads can be worked in parallel. Large reviews can be split across subagents on a faster model.

5. **Reply to the thread.** Each reply should say what you did and why, in plain language. Name the commit when there is one. Example: "Done in abc1234. I moved the date check above the download so a bad date fails right away instead of after the slow step." Reply with:

   ```bash
   gh api graphql -f query='
   mutation($thread:ID!,$body:String!){
     addPullRequestReviewThreadReply(input:{pullRequestReviewThreadId:$thread,body:$body}){
       comment{url}
     }
   }' -f thread=THREAD_ID -f body='Your reply'
   ```

   For conversation comments, use `gh pr comment <pr> --body '...'`.

6. **Resolve the thread** once it is answered and nothing more is owed:

   ```bash
   gh api graphql -f query='
   mutation($thread:ID!){
     resolveReviewThread(input:{threadId:$thread}){thread{isResolved}}
   }' -f thread=THREAD_ID
   ```

7. **Verify.** Re-run the step 3 query and confirm no unresolved threads remain except ones waiting on the reviewer. Check `gh pr checks <pr>` again.

8. **Report to Ben.** Say how many threads were handled, what changed, anything declined or left open and why, and the CI status.

## Writing replies

- Plain language. Avoid jargon, especially: invariant, contract, footgun, idempotent, fused, atomic, comparator, disjoint, oracle, big-endian, bounded, residual, materialize.
- Be specific and candid. Do not just write "Fixed" or "Done".
- Say what was not done as clearly as what was.
- Do not add versioning, provenance or backward-compatibility in response to a review without asking Ben first.
- Follow the repo's AGENTS.md for branching, commit style and checks before pushing.
- When a GitHub handle appears in a reply, wrap it in backticks unless you mean to notify that person.
