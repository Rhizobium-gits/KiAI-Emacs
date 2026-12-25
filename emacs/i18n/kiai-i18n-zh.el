;;; kiai-i18n-zh.el --- Chinese (Simplified) messages for kiAI Emacs  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Auralune

;; This file is not part of GNU Emacs.

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; Each pair is the English text, as written in the code, and its
;; Simplified Chinese.  A missing pair shows the English.  `%s' and the other
;; format specs must stay in the same order.

;;; Code:

(require 'kiai-i18n)

(kiai-i18n-define zh
 "kiAI: disconnected from %s (%s)"
 "kiAI: 与 %s 的连接已断开（%s）"

 "kiAI: %s asks: %s  (%s to answer)"
 "kiAI: %s 提问：%s  （按 %s 回答）"

 "%s is waiting for you"
 "%s 正在等你"

 "Waits for you"
 "等你处理"

 "Working"
 "进行中"

 "Queued"
 "排队中"

 "Done, not seen"
 "已完成，未查看"

 "Failed, not seen"
 "失败，未查看"

 "Seen"
 "已查看"

 "%s finished"
 "%s 已完成"

 "%s failed"
 "%s 失败了"

 "Draft"
 "草稿"

 "Needs you"
 "待你处理"

 "Done"
 "已完成"

 "Failed"
 "失败"

 "Stopped"
 "已停止"

 "Testing"
 "测试中"

 "General"
 "通用"

 "Design"
 "设计"

 "Implement"
 "实现"

 "Research"
 "调研"

 "Review"
 "审查"

 "Lead"
 "统筹"

 " \\[kiai-dispatch] every command  \\[kiai-visit] open  \\[kiai-toggle-peek] peek  \\[kiai-new-task] task  \\[kiai-autopilot] autopilot  \\[kiai-answer] answer  \\[kiai-send] send more"
 " \\[kiai-dispatch] 所有命令  \\[kiai-visit] 打开  \\[kiai-toggle-peek] 预览  \\[kiai-new-task] 任务  \\[kiai-autopilot] 自动驾驶  \\[kiai-answer] 回答  \\[kiai-send] 继续发送"

 "Memory"
 "记忆"

 "Compare"
 "比较"

 "   (\\[kiai-memory] list  \\[kiai-memory-search] search)"
 "   (\\[kiai-memory] 列表  \\[kiai-memory-search] 搜索)"

 "Needs you (%d)"
 "待你处理 (%d)"

 "No tasks yet.\n\n  \\[kiai-plan]  plan: turn a goal into design → implement → review tasks, run in order\n  \\[kiai-new-task]  task: give one job to one agent\n  \\[kiai-compare]  compare: give the same request to several agents, side by side\n"
 "还没有任务。\n\n  \\[kiai-plan]  计划：把目标拆成 设计 → 实现 → 审查 的任务，依次执行\n  \\[kiai-new-task]  任务：把一项工作交给一个智能体\n  \\[kiai-compare]  比较：把同一个请求交给多个智能体，并排对比\n"

 "Tasks"
 "任务"

 "Compare %s  %s  %s%s"
 "比较 %s  %s  %s%s"

 "Plan %s  %s"
 "计划 %s  %s"

 "From %s"
 "来自 %s"

 " \\[kiai-send] send more  \\[kiai-diff] diff  \\[kiai-cancel] stop  \\[kiai-start] restart  \\[kiai-adopt] adopt  \\[kiai-answer] answer  \\[kiai-toggle-entry] fold  \\[kiai] board"
 " \\[kiai-send] 继续发送  \\[kiai-diff] 差异  \\[kiai-cancel] 停止  \\[kiai-start] 重新开始  \\[kiai-adopt] 合并  \\[kiai-answer] 回答  \\[kiai-toggle-entry] 折叠  \\[kiai] 看板"

 "This task was deleted."
 "此任务已删除。"

 "   \\[kiai-answer] to answer"
 "   按 \\[kiai-answer] 回答"

 "%s is working…"
 "%s 正在工作…"

 "Starts when the tasks it waits for are done."
 "所依赖的任务完成后开始。"

 "A draft: \\[kiai-start] starts it."
 "这是草稿：按 \\[kiai-start] 开始。"

 "Request"
 "请求"

 "You"
 "你"

 "Thinking"
 "思考"

 "Plan"
 "计划"

 "More for %s"
 "继续发给 %s"

 " \\[kiai-compose-send] send   \\[kiai-compose-abort] cancel   \\[completion-at-point] complete a field"
 " \\[kiai-compose-send] 发送   \\[kiai-compose-abort] 取消   \\[completion-at-point] 补全字段"

 "kiAI: sent to %s"
 "kiAI: 已发送给 %s"

 "kiAI: gave %s to %s"
 "kiAI: 已将 %s 交给 %s"

 "kiAI: plan %s"
 "kiAI: 计划 %s"

 "kiAI: comparing %s"
 "kiAI: 正在比较 %s"

 "kiAI: recorded %s"
 "kiAI: 已记录 %s"

 "kiAI: %s (what you wrote is kept)"
 "kiAI: %s（你写的内容已保留）"

 "New task"
 "新建任务"

 "An empty Agent means the role's agent.  \\[completion-at-point] completes, \\[kiai-compose-send] creates the task"
 "Agent 为空时使用该角色的默认智能体。\\[completion-at-point] 补全，\\[kiai-compose-send] 创建任务"

 "Question"
 "提问"

 "Design %s → implement %s → review %s   (Template: research starts with research, lead lets a lead agent split the work)"
 "设计 %s → 实现 %s → 审查 %s   (Template: research 从调研开始，lead 由统筹智能体分配工作)"

 "(none: set :test in .kiai/config.eld)"
 "（无：在 .kiai/config.eld 中设置 :test）"

 "(no report yet)"
 "（还没有报告）"

 "Decision"
 "决策"

 "Issue"
 "问题"

 "Experiment"
 "实验"

 "Research note"
 "调研笔记"

 "Note"
 "笔记"

 "Kind"
 "类型"

 "State"
 "状态"

 "Title"
 "标题"

 "By"
 "作者"

 "Date"
 "日期"

 " [search: %s]"
 " [搜索：%s]"

 "kiAI: %s has %d extensions; the board (C-c k k) asks whether to load them"
 "kiAI: %s 有 %d 个扩展；看板（C-c k k）会询问是否加载"

 " %s proposes the extension %s.  Read it (edit it if you like), then \\[kiai-extension-accept] loads it, \\[kiai-extension-reject] declines it"
 " %s 提议了扩展 %s。请先阅读（也可以修改），然后按 \\[kiai-extension-accept] 加载，按 \\[kiai-extension-reject] 拒绝"

 "kiAI: ● waits for you  ◐ working  ◉ done, not seen\nmouse-1: what needs you next"
 "kiAI: ● 等你处理  ◐ 进行中  ◉ 已完成，未查看\nmouse-1: 转到下一项待处理"

 "kiAI: nothing is waiting for you%s"
 "kiAI: 没有等你处理的事项%s"

 " (%d working)"
 " (%d 项进行中)"

 "kiAI: %s %s failed%s"
 "kiAI: %s %s 失败了%s"

 "kiAI: %s %s finished%s"
 "kiAI: %s %s 已完成%s"

 "  %d more (j for the next)"
 "  还有 %d 项（按 j 转到下一项）"

 "kiAI: no tasks (not connected to any project)"
 "kiAI: 没有任务（未连接任何项目）"

 " No project is\n connected.\n\n"
 " 没有已连接的\n 项目。\n\n"

 " Opening a file of a project\n with .kiai connects to it.\n \\[kiai] opens the board\n"
 " 打开带有 .kiai 的项目中的\n 文件，即可连接该项目。\n 按 \\[kiai] 打开看板\n"

 "%d more (k for the board)"
 "另有 %d 项（按 k 打开看板）"

 "Other projects"
 "其他项目"

 "RET connects"
 "按 RET 连接"

 "kiAI: connecting to %s…"
 "kiAI: 正在连接 %s…"

 "Quick question"
 "快速提问"

 "Run `npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp`"
 "运行 `npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp`"

 "Log in to the Codex CLI (bundled with ChatGPT.app, or `npm i -g @openai/codex`)"
 "登录 Codex CLI（ChatGPT.app 自带，或使用 `npm i -g @openai/codex` 安装）"

 "Run `gemini` once in a terminal to log in"
 "在终端中运行一次 `gemini` 以登录"

 "Write a plist such as (:test \"make check\" ...)"
 "请写成 plist，例如 (:test \"make check\" ...)"

 "%s is not read: write the settings in config.eld (an Emacs Lisp plist) in the same folder"
 "不会读取 %s：请把设置写在同一文件夹的 config.eld（Emacs Lisp 的 plist）中"

 ";;; sample.el --- A sample kiAI project extension  -*- lexical-binding: t; -*-

;; The .el files in this folder (.kiai/ext/) are loaded when Emacs opens
;; this project (the first time, you are asked).  They are ordinary Emacs
;; Lisp.  Agents can propose extensions too, with the MCP tool
;; extension_write: a proposal is shown in Emacs, and does nothing until
;; you load it with C-c C-c.
;;
;; Hooks (each function gets one argument, the event's plist):
;;   kiai-task-created-functions  kiai-task-done-functions  kiai-task-failed-functions
;;   kiai-memory-added-functions  kiai-compare-done-functions  kiai-permission-functions

;; Record every failed task as an issue in the project memory.
(add-hook 'kiai-task-failed-functions
          (lambda (event)
            (let ((task (plist-get event :task)))
              (kiai-memory-add \"issue\"
                                (concat \"Task failed: \" (plist-get task :title))
                                (or (plist-get task :error) \"\")))))

;; M-x kiai-git-status-summary
(defun kiai-git-status-summary ()
  \"Show `git status --short' of the current kiAI project in the echo area.\"
  (interactive)
  (let ((default-directory (kiai-root)))
    (message \"%s\" (string-trim (shell-command-to-string \"git status --short\")))))
"
 ";;; sample.el --- kiAI 项目扩展示例  -*- lexical-binding: t; -*-

;; 此文件夹（.kiai/ext/）中的 .el 文件会在 Emacs 打开此项目时加载
;; （第一次会询问你）。它们就是普通的 Emacs Lisp。
;; 智能体也可以通过 MCP 工具 extension_write 提议扩展：提议会显示在
;; Emacs 中，在你用 C-c C-c 加载之前不会产生任何作用。
;;
;; 可用的钩子（每个函数接收一个参数，即事件的 plist）：
;;   kiai-task-created-functions  kiai-task-done-functions  kiai-task-failed-functions
;;   kiai-memory-added-functions  kiai-compare-done-functions  kiai-permission-functions

;; 把每个失败的任务作为问题（issue）记入项目记忆。
(add-hook 'kiai-task-failed-functions
          (lambda (event)
            (let ((task (plist-get event :task)))
              (kiai-memory-add \"issue\"
                                (concat \"任务失败：\" (plist-get task :title))
                                (or (plist-get task :error) \"\")))))

;; M-x kiai-git-status-summary
(defun kiai-git-status-summary ()
  \"Show `git status --short' of the current kiAI project in the echo area.\"
  (interactive)
  (let ((default-directory (kiai-root)))
    (message \"%s\" (string-trim (shell-command-to-string \"git status --short\")))))
"

 ";; kiAI settings for this project, merged over ~/.kiai/config.eld.
;; An Emacs Lisp plist: remove the ;; in front of what you use.
(
 ;; :test \"make check\"     ; the project's tests: run by comparisons, checks, reviews and kiai auto
 ;; :max-parallel 4
 ;; :language en            ; en ja zh ko es fr de
 ;; :verify \"auto\"          ; who checks finished work: auto (the model on this computer), an agent, or off
 ;; :auto (:merge \"ai\" :rounds 3 :remix \"auto\")  ; kiai auto: who decides to merge (ai or human), rounds of fixes, who remixes work that keeps failing (an agent, auto or off)
 ;; :review (:watch nil :every 10)  ; t: review new pull requests on GitHub every 10 minutes
 ;; :brain (:paths (\"~/Notes\") :agents (\"local\"))  ; your notes, read only, for these agents
 ;;   with :grow \"~/Notes/kiAI\" in :brain, kiAI appends what it learned to that folder, and only there
 ;; :lessons (:learn t :give 3 :writer \"local\")  ; lessons from what checks sent back: learn them, how many an implementer gets, who words them (off: the check's words)
 ;; :roles (:architect \"claude\" :implementer \"codex\" :researcher \"gemini\" :reviewer \"claude\")
 ;; :agents (:claude (:permissions \"ask\"      ; ask: you decide / allow: always
 ;;                   :mode \"acceptEdits\"))   ; ACP session mode
 )
"
 ";; 此项目的 kiAI 设置，会叠加在 ~/.kiai/config.eld 之上。
;; 内容是 Emacs Lisp 的 plist：去掉要用的项前面的 ;; 即可。
(
 ;; :test \"make check\"     ; 项目的测试：比较、检查、审查和 kiai auto 时运行
 ;; :max-parallel 4
 ;; :language en            ; en ja zh ko es fr de
 ;; :verify \"auto\"          ; 谁来检查完成的工作：auto（这台计算机上的模型）、某个代理，或 off
 ;; :auto (:merge \"ai\" :rounds 3 :remix \"auto\")  ; kiai auto: 由谁决定合并（ai 或 human），修正轮数，由哪个代理重混一再未通过检查的工作（代理名、auto 或 off）
 ;; :review (:watch nil :every 10)  ; t：每 10 分钟审查 GitHub 上新的拉取请求
 ;; :brain (:paths (\"~/Notes\") :agents (\"local\"))  ; 你自己的笔记（只读），以及可以读取它们的智能体
 ;;   在 :brain 中加入 :grow \"~/Notes/kiAI\" 后，kiAI 会把学到的内容追加到该文件夹，且只写在那里
 ;; :lessons (:learn t :give 3 :writer \"local\")  ; 从检查退回的内容中得到的经验: 是否学习、交给实现者的条数、由谁写成一句话（off: 保留检查的原话）
 ;; :roles (:architect \"claude\" :implementer \"codex\" :researcher \"gemini\" :reviewer \"claude\")
 ;; :agents (:claude (:permissions \"ask\"      ; ask: 由你决定 / allow: 总是允许
 ;;                   :mode \"acceptEdits\"))   ; ACP 会话模式
 )
"

 "# Project memory\n\nDecisions, open issues, experiments, research and notes left by kiAI and its agents.\nOne Markdown file each, so they are committed and versioned with the code.\n"
 "# 项目记忆\n\nkiAI 及其智能体留下的决策（decision）、未解决的问题（issue）、实验（experiment）、调研（research）和笔记（note）。\n每条一个 Markdown 文件，因此可以和代码一起提交并保留历史。\n"

 "Stopped because kiAI restarted.  Send more to go on."
 "kiAI 已重启，因此任务已停止。继续发送即可恢复。"

 "Could not prepare the task: %s"
 "无法准备任务：%s"

 "The changes of %s conflicted and were not merged: %s"
 "%s 的更改有冲突，未能合并：%s"

 "Could not start the agent: %s"
 "无法启动智能体：%s"

 "The agent stopped (%s)"
 "智能体已停止（%s）"

 "Other tasks wait for this task"
 "其他任务正在等待此任务"

 "The agent's process ended.  %s"
 "智能体的进程已结束。%s"

 "Permission"
 "权限请求"

 "Allowed automatically: %s"
 "已自动允许：%s"

 "Comparing needs at least two agents"
 "比较至少需要两个智能体"

 "Compare %s: %s"
 "比较 %s：%s"

 "Compare: %s"
 "比较：%s"

 "This task has no branch yet"
 "此任务还没有分支"

 "A task that is still working cannot be adopted"
 "仍在进行中的任务无法合并"

 "Adopted into %s (%s)"
 "已合并到 %s（%s）"

 "Adopted “%s” into %s"
 "已将“%s”合并到 %s"

 "Extension %s was loaded"
 "已加载扩展 %s"

 "Extension %s was not loaded"
 "未加载扩展 %s"

 "kiAI %s: checking the setup"
 "kiAI %s：环境检查"

 " (29.1 or later is needed)"
 " (需要 29.1 或更高版本)"

 "Startup"
 "启动用时"

 "%s s"
 "%s 秒"

 "kiAI's Lisp"
 "kiAI 的 Lisp"

 "Kernel and agents"
 "内核与智能体"

 "not found"
 "未找到"

 "Kernel"
 "内核"

 "%s runs kiai-kernel.el"
 "由 %s 运行 kiai-kernel.el"

 "ready"
 "可用"

 "This project"
 "此项目"

 "%s (its kernel is running)"
 "%s（内核正在运行）"

 "%s (its kernel is not running yet)"
 "%s（内核尚未启动）"

 "Settings"
 "设置"

 "Other"
 "其他"

 "Errors at startup"
 "启动时的错误"

 "none"
 "无"

 "What needs you next"
 "下一项待处理"

 "Questions waiting for you, then finished tasks you have not seen"
 "先是等你回答的问题，然后是你还没查看的已完成任务"

 "Sidebar"
 "侧边栏"

 "The agents of every connected project"
 "所有已连接项目的智能体"

 "Ask about where you are, in a window from the top"
 "在顶部弹出的窗口中，就当前位置提问"

 "Go to a task..."
 "转到任务..."

 "Board"
 "看板"

 "The tasks and questions of this project"
 "此项目的任务和待回答的问题"

 "New task..."
 "新建任务..."

 "Ask about the selection..."
 "就所选内容提问..."

 "Plan..."
 "制定计划..."

 "Compare agents..."
 "比较智能体..."

 "Answer a question"
 "回答问题"

 "Search memory..."
 "搜索记忆..."

 "Record in memory..."
 "记入记忆..."

 "Extensions folder"
 "扩展文件夹"

 "Check the setup"
 "检查环境"

 "Open my settings"
 "打开我的设置"

 "kiAI: bad message from kernel: %S"
 "kiAI: 来自内核的消息有误：%S"

 "kiAI: %s timed out"
 "kiAI: %s 超时"

 "kiAI needs a git repository"
 "kiAI 需要 git 仓库"

 "kiAI: the kernel did not start; see %s"
 "kiAI: 内核未能启动；请查看 %s"

 "kiAI project: "
 "kiAI 项目: "

 "unavailable"
 "不可用"

 "needs setup"
 "需要设置"

 "%d working"
 "%d 项进行中"

 "No task here"
 "此处没有任务"

 "No task %s"
 "没有任务 %s"

 "No tasks"
 "没有任务"

 "kiAI: started %s"
 "kiAI: 已开始 %s"

 "kiAI: stopped %s"
 "kiAI: 已停止 %s"

 "kiAI: deleted %s"
 "kiAI: 已删除 %s"

 "kiAI: adopted %s as %s"
 "kiAI: 已将 %s 合并为提交 %s"

 "kiAI: no changes yet"
 "kiAI: 还没有更改"

 "Task %s has no worktree yet"
 "任务 %s 还没有 worktree"

 "Copied %s"
 "已复制 %s"

 "No permission requests"
 "没有权限请求"

 "Answer: "
 "回答: "

 "The separator line is missing"
 "缺少分隔线"

 "Nothing to send"
 "没有要发送的内容"

 "Write the goal below the separator"
 "请在分隔线下方写目标"

 "Discard this text? "
 "要丢弃这段文字吗? "

 "Comparison: "
 "比较: "

 "Prompt"
 "请求内容"

 "No file for %s"
 "%s 没有对应的文件"

 "No record here"
 "此处没有记录"

 "Search memory: "
 "搜索记忆: "

 "Kind (empty for all): "
 "类型（留空表示全部）: "

 "Record: "
 "记录: "

 "Kind: "
 "类型: "

 "kiAI: %s proposed extension %s — review it in %s"
 "kiAI: %s 提议了扩展 %s，请在 %s 中查看"

 "kiAI: loaded %s"
 "kiAI: 已加载 %s"

 "kiAI: removed %s"
 "kiAI: 已移除 %s"

 "Task: "
 "任务: "

 "Nothing here"
 "此处没有内容"

 "Not a connected project"
 "不是已连接的项目"

 "%s is not waiting for you"
 "%s 没有在等你"

 "Write the request below the separator"
 "请在分隔线下方写请求"

 "Not a task"
 "不是任务"

 "Put a .gguf model in ~/.kiai/models, or set :local (:model \"...\") in config.eld"
 "请把 .gguf 模型放到 ~/.kiai/models，或在 config.eld 中设置 :local (:model \"...\")"

 "The model %s does not exist"
 "模型 %s 不存在"

 "Install llama.cpp (%s) for llama-server"
 "请安装 llama.cpp 以使用 llama-server（%s）"

 "llama-server did not start in %d minutes%s; see %s"
 "llama-server 在 %d 分钟内没有启动%s；请查看 %s"

 " (the computer is busy: a load of %.0f on %d cores)"
 "（计算机繁忙：负载 %.0f，%d 个核心）"

 "llama-server stopped while it was starting. The end of %s:\n\n%s"
 "llama-server 在启动过程中停止了。%s 的末尾：\n\n%s"

 "The local model could not run (%s), so kiAI ran only the project's tests; no one read the code."
 "本地模型无法运行（%s），因此 kiAI 只运行了项目的测试；没有人阅读代码。"

 "Local model: %d steps, read %d new tokens at %.0f/s (%d more from the cache), wrote %d at %.1f/s, %.0f s"
 "本地模型：%d 步，新读取 %d 个词元，%.0f/秒（另有 %d 个来自缓存），生成 %d 个，%.1f/秒，共 %.0f 秒"

 "Local model: %s"
 "本地模型：%s"

 "kiAI: stopped the local model"
 "kiAI: 已停止本地模型"

 "kiAI: the local model is not running"
 "kiAI: 本地模型未在运行"

 "Verify"
 "验证"

 "%s found problems in %s: see %s"
 "%s 在 %s 中发现了问题：见 %s"

 "passed"
 "通过"

 "found problems"
 "发现问题"

 "checking"
 "检查中"

 "no verdict"
 "无结论"

 "named in :roles"
 "由 :roles 指定"

 "named in :verify"
 "由 :verify 指定"

 "runs on this computer"
 "在这台计算机上运行"

 "the least busy that can run"
 "可运行的智能体中最空闲的"

 "%s is busy"
 "%s 正忙"

 "%s cannot run now"
 "%s 现在无法运行"

 "in a session of its own"
 "在独立的会话中"

 "%d tasks at work"
 "%d 个任务进行中"

 "Started: %s"
 "已开始：%s"

 "Stopped by a person"
 "已手动停止"

 "Autopilot"
 "自动驾驶"

 "Stopped: %s"
 "已停止：%s"

 "Opened by the kiAI autopilot (run %s)."
 "由 kiAI 自动驾驶创建（运行 %s）。"

 "Opened issue %s"
 "已创建 issue %s"

 "chosen by a person"
 "手动指定"

 "No agent can work now"
 "现在没有可以工作的智能体"

 "Implementing: %s"
 "实现：%s"

 "The implementer stopped (%s)"
 "负责实现的智能体已停止（%s）"

 "The implementer changed nothing"
 "负责实现的智能体没有做任何更改"

 "The fix changed nothing"
 "修复没有带来任何更改"

 "No agent can check the work now"
 "现在没有可以检查这项工作的智能体"

 "Checking: %s"
 "检查：%s"

 "The check passed (%s)"
 "检查通过（%s）"

 "The check found problems"
 "检查发现了问题"

 "The check %s gave no verdict"
 "检查 %s 没有给出结论"

 "The check %s did not finish (%s)"
 "检查 %s 未完成（%s）"

 "%s, and %d rounds of fixes are used up"
 "%s，%d 轮修复已用完"

 "Problems in %s, round %d"
 "%s 中的问题（第 %d 轮）"

 "Found by kiAI task %s (%s) for %s."
 "由 kiAI 任务 %s（%s）针对 %s 发现。"

 "%s, recorded as %s; fixing, round %d"
 "%s，已记录为 %s；正在修复，第 %d 轮"

 "The work does not merge cleanly into %s: %s"
 "这项工作无法干净地合并到 %s：%s"

 "The work has no changes against %s"
 "这项工作与 %s 相比没有更改"

 "Committed %s on %s"
 "已将 %s 提交到 %s"

 "Pushed the fixes to %s"
 "已将修复推送到 %s"

 "Opened pull request %s"
 "已创建拉取请求 %s"

 "Summary"
 "概要"

 "Background"
 "背景"

 "Issue %s, taken on by the kiAI autopilot (run %s): %s implemented it and %s checked it."
 "issue %s 由 kiAI 自动驾驶接手（运行 %s）：%s 负责实现，%s 负责检查。"

 "Changes"
 "变更内容"

 "How to test"
 "测试方法"

 "No test command is set (:test)."
 "未设置测试命令（:test）。"

 "Related issues"
 "相关 issue"

 "Ready for you to merge: %s"
 "待你合并：%s"

 "No agent can judge the work now"
 "现在没有可以裁定这项工作的智能体"

 "Judge"
 "裁定"

 "Judging: %s"
 "裁定：%s"

 "The judge said merge (%s)"
 "裁定为合并（%s）"

 "The judge said do not merge"
 "裁定为不合并"

 "The judge %s gave no decision"
 "裁定 %s 没有给出结论"

 "Ready to merge %s into %s, but your checkout is not on it or has changes"
 "可以将 %s 合并到 %s，但你的工作副本不在该分支上，或有未提交的更改"

 "Merged into %s%s"
 "已合并到 %s%s"

 "Autopilot %s  %s"
 "自动驾驶 %s  %s"

 "opening the issue"
 "正在创建 issue"

 "working"
 "工作中"

 "fixing, round %d"
 "修复中，第 %d 轮"

 "judging"
 "裁定中"

 "merging"
 "合并中"

 "Goal for the autopilot: "
 "自动驾驶的目标: "

 "Agent: "
 "智能体: "

 "kiAI: autopilot %s started: %s"
 "kiAI: 自动驾驶 %s 已开始：%s"

 "Autopilot..."
 "自动驾驶..."

 "Take a goal to a merged pull request: issue, work, checks, review, merge"
 "从目标到合并的拉取请求：issue、工作、检查、审查、合并"

 "Posted a review on #%d: %s"
 "已在 #%d 上发布审查：%s"

 "Could not post the review: %s"
 "无法发布审查：%s"

 "The review %s did not finish (%s)"
 "审查 %s 没有完成（%s）"

 "No agent can review now"
 "现在没有可以审查的智能体"

 "The head of pull request #%d (%s) could not be fetched"
 "无法获取拉取请求 #%d 的最新提交（%s）"

 "Reviewing a pull request needs a GitHub origin and the GitHub CLI (gh)"
 "审查拉取请求需要 GitHub 上的 origin 和 GitHub CLI（gh）"

 "Give the number of a pull request"
 "请给出拉取请求的编号"

 "Review: changes suggested"
 "审查：建议修改"

 "Review: looks good"
 "审查：没有问题"


 "Judge: merge"
 "裁定：合并"

 "What each check and the judge found is posted below, as reviews."
 "每次检查和裁定的结果都作为审查发布在下面。"

 "Check: found problems"
 "检查：发现问题"

 "Check: passed"
 "检查：通过"

 "Posted on %s: %s"
 "已发布到 %s：%s"

 "By %s in kiAI (task %s)."
 "由 kiAI 中的 %s 撰写（任务 %s）。"

 "kiAI: %s is reviewing #%d; the review goes on the pull request"
 "kiAI: %s 正在审查 #%d；审查结果会发布到拉取请求上"

 "Pull request number: "
 "拉取请求编号: "

 "Review PR"
 "审查 PR"

 "Review Pull Request..."
 "审查拉取请求..."

 "Have an agent review a pull request and comment on it"
 "让智能体审查拉取请求并发表评论"

 "The review %s gave no verdict, so nothing was posted"
 "审查 %s 没有给出结论，所以没有发布任何内容"
 "No test command is set (`:test` in .kiai/config.eld), so kiAI ran no tests."
 "未设置测试命令（.kiai/config.eld 中的 `:test`），所以 kiAI 没有运行测试。"
 "Tests run by kiAI (`%s`): passed in %.1f s."
 "kiAI 运行的测试（`%s`）：%.1f 秒内通过。"
 "Tests run by kiAI (`%s`): failed (exit %d) in %.1f s."
 "kiAI 运行的测试（`%s`）：失败（退出码 %d，%.1f 秒）。"

 "Problems in %s: %s"
 "%s 中的问题：%s"

 "The fix changed nothing; asking again, with the implementer's answer"
 "修复没有带来任何更改；附上负责实现的智能体的回答，再问一次"

 "Search your notes: "
 "搜索笔记："

 "Notes that match \"%s\""
 "与“%s”匹配的笔记"

 "No notes match."
 "没有匹配的笔记。"

 "No notes are set: add :brain (:paths (\"~/Notes\")) to config.eld"
 "尚未设置笔记：请在 config.eld 中加入 :brain (:paths (\"~/Notes\"))"

 "Search my notes..."
 "搜索我的笔记..."

 "Search your own notes (Obsidian or another folder), read only"
 "搜索你自己的笔记（Obsidian 或其他文件夹），只读"
 "Local model: the reply ran past %d tokens and was cut off"
 "本地模型：回复超过 %d 个词元，已截断"
 "Remix"
 "重混"
 "Remix: %s fixes a copy of the work of %s at the same time (%s)"
 "重混：%s 同时修正 %s 的工作副本（%s）"
 "%s stopped (%s)"
 "%s 已停止（%s）"
 "%s changed nothing"
 "%s 什么也没改"
 "The fix of %s changed nothing"
 "%s 的修正什么也没改"
 "The check of %s: %s (%s)"
 "%s 的检查：%s（%s）"
 "only it passed the check"
 "只有它通过了检查"
 "Neither attempt can go on"
 "两个尝试都无法继续"
 "Keeping the work of %s (%s): %s"
 "保留 %s 的工作（%s）：%s"
 "Both attempts passed, and no agent can compare them now"
 "两个尝试都通过了，但现在没有代理可以比较它们"
 "Pick"
 "比较"
 "Both attempts passed the check; comparing them: %s"
 "两个尝试都通过了检查；比较它们：%s"
 "%s picked it"
 "%s 选择了它"
 "The comparison %s gave no answer"
 "比较 %s 没有给出答案"
 "comparing two attempts"
 "正在比较两个尝试"
 "The work keeps falling behind %s"
 "工作一再落后于 %s"
 "Brought %s into the work, which had fallen behind"
 "已将 %s 并入落后的工作"
 "The work conflicts with %s, which moved on; %s resolves it (%s)"
 "工作与已更新的 %s 冲突；由 %s 解决（%s）"
 "it passed this work before"
 "之前通过了这项工作"
 "The judge said do not merge (%s)"
 "裁定为不合并（%s）"
 "The tests failed after %s resolved the conflicts"
 "%s 解决冲突后，测试未通过"
 "Running the tests on the work of %s"
 "正在对 %s 的工作运行测试"
 "%s could not resolve the conflicts"
 "%s 未能解决冲突"
 "%s resolved the conflicts in %s"
 "%s 解决了 %s 中的冲突"
 "The work conflicts with %s, which moved on; %s, on this computer, resolves it (%s)"
 "工作与已更新的 %s 冲突；由本机上的 %s 解决（%s）"
 "Resolve"
 "解决"
 "it passed the check first"
 "它先通过了检查"
 "The tests of %s failed; fixing, round %d"
 "%s 的测试未通过；正在修复，第 %d 轮"
 "Problems in the work of %s, recorded as %s; fixing, round %d"
 "%s 的工作有问题，已记录为 %s；正在修复，第 %d 轮"
 "%s used up its %d rounds of fixes"
 "%s 已用完 %d 轮修复"
 "%s; fixing, round %d"
 "%s；正在修复，第 %d 轮"
 "The work has no check that passed"
 "这项工作没有通过的检查"
 "The check passed; waiting for the judge"
 "检查已通过；正在等待裁定"
 "The judge said do not merge; waiting for the check"
 "裁定为不合并；正在等待检查"
 "The tests failed"
 "测试未通过"
 "The tests failed (%s)"
 "测试未通过（%s）"
 "The tests passed (%s)"
 "测试通过（%s）"
 "%s did not pass, and the other attempt did"
 "%s 未通过检查，另一个尝试通过了"
 "The agent did not start in time; starting it again"
 "智能体未能按时启动，正在重新启动"
 "kiAI journal, %s"
 "kiAI 日志（%s）"
 "kiAI writes here what happened in this project: one comment each time `kiai` runs, and when a batch of `kiai auto` has ended. Leave it open."
 "kiAI 在这里记录这个项目中发生的事：每次运行 `kiai` 时，以及每批 `kiai auto` 结束时，各写一条评论。请保持打开。"
 "Journal: written, not recorded (a dry run)"
 "日志：已写好，未记录（试运行）"
 "Journal: could not record it: %s"
 "日志：无法记录：%s"
 "Journal: recorded in %s"
 "日志：已记录在 %s"
 "_Written by %s on this computer from the facts below, which kiAI gathered._"
 "_由本机上的 %s 根据 kiAI 收集的以下事实写成。_"
 "Journal"
 "日志"
 "Nothing happened since %s."
 "自 %s 以来什么也没有发生。"
 "(on this computer: no cloud tokens)"
 "（在本机上：不用云端的令牌）"
 "Tokens"
 "令牌"
 "%d for `kiai auto` to take on; %d of them smaller points from checks."
 "`kiai auto` 要处理 %d 个；其中 %d 个是检查提出的小问题。"
 "Open issues (%d)"
 "未关闭的 issue（%d）"
 "Commits (%d)"
 "提交（%d）"
 "Stopped by a person (%d)"
 "被人停止（%d）"
 "Under way (%d)"
 "进行中（%d）"
 "Waiting for a person (%d)"
 "等待人处理（%d）"
 "Merged (%d)"
 "已合并（%d）"
 "From %s to %s."
 "从 %s 到 %s。"
 "Until %s."
 "截至 %s。"
 "%d rounds of fixes, %.0f min"
 "修改 %d 轮，%.0f 分钟"
 "Merged into %s by the kiAI autopilot (run %s)."
 "已合并到 %s（kiAI 自动驾驶，运行 %s）。"
 "Smaller points, for later: %s"
 "留待以后的小问题：%s"
 "Could not record the smaller points: %s"
 "无法记录这些小问题：%s"
 "Listed by kiAI task %s (%s), whose check passed the work of %s: they did not hold up its merge."
 "由 kiAI 任务 %s（%s）列出，它的检查已通过 %s 的工作：这些问题没有阻止合并。"
 "Follow-ups from %s"
 "%s 留待以后的小问题"
 "Waiting for its turn: %s"
 "等待轮到：%s"
 "Kept the lines that this work and %s both added (%s)"
 "这项工作和 %s 都只是添加了行，已保留两者（%s）"
 "%s hit its usage limit and rests until %s; checking again"
 "%s 已达到用量上限，休息到 %s；重新检查"
 "The check %s did not finish (%s); checking again"
 "检查 %s 未完成（%s）；重新检查"
 "%s hit its usage limit and rests until %s; judging again"
 "%s 已达到用量上限，休息到 %s；重新判定"
 "The judge %s did not finish (%s); judging again"
 "判定 %s 未完成（%s）；重新判定"
 "The agent shell of %s.  One line, one action: help lists the lines."
 "%s 的智能体 Shell。一行一个操作：输入 help 列出可用的行。"
 "Agent shell"
 "智能体 Shell"
 "One short line per action: a task for an agent, an issue for the autopilot, a search"
 "一行一个操作：给智能体的任务、交给自动驾驶的 issue、搜索"

 "Lesson"
 "经验"

 "Lessons for kiAI's agents on every project: one a line, as - lesson"
 "在所有项目中告诉 kiAI 智能体的经验：每行一条，写成 - 经验"

 "kiAI lessons, %s"
 "kiAI 经验（%s）"

 "Learned a lesson from what was sent back: %s"
 "已从被退回的内容中记录经验：%s"

 "Lesson: "
 "经验："

 "Lesson for all your projects: "
 "适用于你所有项目的经验："
 "No plan B: the last %d in this project were not kept (`kiai stats')"
 "不启动 B 计划：本项目最近 %d 次都未被采用（`kiai stats'）"
 "%s changed nothing in the copy of the work"
 "%s 没有改动工作的副本"
 "(this computer)"
 "（这台电脑）"
 "kiAI command (C-g to leave): "
 "kiAI 命令（C-g 退出）: "
 "No kiAI command on %s"
 "%s 上没有 kiAI 命令"
 "This task"
 "这个任务"
 "Open"
 "打开"
 "Peek"
 "预览"
 "Send more"
 "继续发送"
 "Diff"
 "差异"
 "Start or resume"
 "开始或继续"
 "Stop"
 "停止"
 "Adopt into this branch"
 "并入这个分支"
 "Delete"
 "删除"
 "Look"
 "查看"
 "Refresh"
 "刷新"
 "Ask"
 "询问"
 "Explain this"
 "解释这段"
 "Find bugs here"
 "找这里的错误"
 "Write tests for this"
 "为这段写测试")

(provide 'kiai-i18n-zh)
;;; kiai-i18n-zh.el ends here
