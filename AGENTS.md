# Product and UX priorities

The user's explicit priority is **user experience first**. Design from the user's perspective; improving their experience is a requirement, not a final visual polish step.

- Start with the user's goal, expected entry point, and complete journey before choosing screens or technical abstractions. Check both first use and routine use.
- Organize the product around user tasks. Saving and managing credentials belongs in the vault; Settings should hold integration setup and background behavior.
- Use language users understand. Explain concepts through concrete examples and outcomes. Do not require users to understand internal terms such as `profile`, field references, or environment injection before they can begin.
- Provide sensible defaults and guided setup. Reveal technical details progressively while keeping permission scope and security consequences clear.
- Connect each step to the next: after saving a key, show how to provide it to a tool; after configuring a tool, show how to use it again.
- Treat discoverability, clarity, effort, feedback, and recovery as part of feature correctness. A working backend or attractive panel alone does not make a workflow complete. Distinguish a design walkthrough from actual user testing when reporting validation.
- Use the app's existing `.thinScroller()` for scrollable views, including native Lists, Forms and picker lists. Keep the slim hover/scroll thumb consistent with the rest of the app; do not leave the system scrollbar or introduce a separate scrollbar design.
- Use the existing `AppSegmented` for segmented tabs and choices, including Access Permissions/History. Do not substitute the system segmented Picker or create another segmented-control style.
- Keep Access history visually quiet: app/key information on the left, outcome and its monochrome icon together on the right in a compact outlined badge (10pt text, 9pt icon), with the time below and outside the badge. The outcome icon and text share the same color. The group has no background fill; do not add separate icon tiles or colored outcome fills. Use color sparingly for meaningful exceptions rather than decorating every result.

For local API keys, use the journey **save a key → provide it to a tool/project → review authorization → use it again** as the product model. Keep Bitwarden/Vaultwarden compatibility and existing security protections underneath that experience.


# Echo versioning and delivery reports

- Echo owns its version independently of the upstream repository. Update `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml` for each delivered update. Start at Echo 0.1.0 Build 5. Increment the patch version for fixes and polish, minor version for new feature groups, and build number monotonically for every delivered build. Keep `BrowserExtension/WebExtension/package.json` and `site/package.json` at the same version.
- For every Echo version update, prepend a row to the root `Version.md` with version, Build, local date and a concise Chinese summary. Add matching user-facing details to `CHANGELOG.md` in the same commit and preserve upstream history. Run `python3 scripts/check-version.py` before delivery. Keep both README links repository-relative so GitHub and Gitea display the same record on their own host. Echo release tags use `echo-vX.Y.Z`.
- 每次推送到 GitHub 和 Gitea 的 Echo 提交标题统一使用 `类型: 中文摘要 (X.Y.Z)`，例如 `fix: 修复首页图片加载失败 (0.2.5)`。末尾使用一个空格和半角括号，版本号取该提交中 `project.yml` 的 `MARKETING_VERSION`，不加 v 或 Build。纯文档和规范提交沿用当前版本。推送前核对标题与版本一致，交付报告第二行原样引用完整标题。
- Push each delivered update to both the GitHub remote (`origin`) and the Gitea remote (`gitea`) on `main`, and verify both remote commit IDs. Keep the shared README and Simplified Chinese README illustrated with current, synthetic-data screenshots when UI changes warrant it.
- Run native diagnostic and demo scenes in a separately identified app bundle so their window restoration and macOS menu bar item state cannot replace the installed user app’s preferences. After installation, check the actual menu bar item with the user’s existing visibility preference.
- Report every completed update in Chinese with the Echo version and Build number first, a concise list of changes, actual test and build results, and actual commit, push, deployment or installation status when applicable. Include the short commit ID and subject only when a commit exists. Never claim a push, build, installation or verification that did not occur.
- Use a two-line blockquote for the delivery summary. Start with the Echo version and Build, the checks that passed, the verified push destinations and the short commit ID in inline code. Put the commit subject on the next line. State any failed, pending or unverified work separately. Only report browser acceptance after exercising the browser interaction.

## Gitea 共享构建

- main 推送使用 paths-ignore 跳过仅修改 AGENTS.md、根目录 README*.md、CHANGELOG.md 或 docs/**/*.md 的提交。混合代码变更必须构建，保留 workflow_dispatch。发布时不得把旧构件改标为新 SHA。
- 每个任务设置 timeout-minutes: 45。Maia 对排队或执行满 30 分钟的任务告警，结束后检查容器和网络。核实 Task ID 和 Gitea 状态后再处理异常，禁止按名称批量清理。
