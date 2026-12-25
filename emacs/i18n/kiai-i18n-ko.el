;;; kiai-i18n-ko.el --- Korean messages for kiAI Emacs  -*- lexical-binding: t; -*-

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
;; Korean.  A missing pair shows the English.  `%s' and the other
;; format specs must stay in the same order.

;;; Code:

(require 'kiai-i18n)

(kiai-i18n-define ko
 "kiAI: disconnected from %s (%s)"
 "kiAI: %s 연결이 끊어졌습니다 (%s)"

 "kiAI: %s asks: %s  (%s to answer)"
 "kiAI: %s의 질문: %s  (%s 키로 답변)"

 "%s is waiting for you"
 "%s에서 답변을 기다리고 있습니다"

 "Waits for you"
 "답변 대기"

 "Working"
 "작업 중"

 "Queued"
 "대기열"

 "Done, not seen"
 "완료, 미확인"

 "Failed, not seen"
 "실패, 미확인"

 "Seen"
 "확인함"

 "%s finished"
 "%s 완료"

 "%s failed"
 "%s 실패"

 "Draft"
 "초안"

 "Needs you"
 "확인 필요"

 "Done"
 "완료"

 "Failed"
 "실패"

 "Stopped"
 "중지됨"

 "Testing"
 "테스트 중"

 "General"
 "일반"

 "Design"
 "설계"

 "Implement"
 "구현"

 "Research"
 "조사"

 "Review"
 "리뷰"

 "Lead"
 "총괄"

 " \\[kiai-dispatch] every command  \\[kiai-visit] open  \\[kiai-toggle-peek] peek  \\[kiai-new-task] task  \\[kiai-autopilot] autopilot  \\[kiai-answer] answer  \\[kiai-send] send more"
 " \\[kiai-dispatch] 모든 명령  \\[kiai-visit] 열기  \\[kiai-toggle-peek] 미리 보기  \\[kiai-new-task] 작업  \\[kiai-autopilot] 자동 운전  \\[kiai-answer] 답하기  \\[kiai-send] 이어서 보내기"

 "Memory"
 "메모리"

 "Compare"
 "비교"

 "   (\\[kiai-memory] list  \\[kiai-memory-search] search)"
 "   (\\[kiai-memory] 목록  \\[kiai-memory-search] 검색)"

 "Needs you (%d)"
 "확인 필요 (%d)"

 "No tasks yet.\n\n  \\[kiai-plan]  plan: turn a goal into design → implement → review tasks, run in order\n  \\[kiai-new-task]  task: give one job to one agent\n  \\[kiai-compare]  compare: give the same request to several agents, side by side\n"
 "아직 작업이 없습니다.\n\n  \\[kiai-plan]  계획: 목표를 설계 → 구현 → 리뷰 작업으로 나누어 차례로 실행\n  \\[kiai-new-task]  작업: 한 가지 일을 에이전트 하나에게 맡기기\n  \\[kiai-compare]  비교: 같은 요청을 여러 에이전트에게 보내 나란히 보기\n"

 "Tasks"
 "작업"

 "Compare %s  %s  %s%s"
 "비교 %s  %s  %s%s"

 "Plan %s  %s"
 "계획 %s  %s"

 "From %s"
 "%s에서"

 " \\[kiai-send] send more  \\[kiai-diff] diff  \\[kiai-cancel] stop  \\[kiai-start] restart  \\[kiai-adopt] adopt  \\[kiai-answer] answer  \\[kiai-toggle-entry] fold  \\[kiai] board"
 " \\[kiai-send] 이어서 보내기  \\[kiai-diff] 변경 내용  \\[kiai-cancel] 중지  \\[kiai-start] 다시 시작  \\[kiai-adopt] 반영  \\[kiai-answer] 답변  \\[kiai-toggle-entry] 접기  \\[kiai] 보드"

 "This task was deleted."
 "이 작업은 삭제되었습니다."

 "   \\[kiai-answer] to answer"
 "   \\[kiai-answer] 키로 답변"

 "%s is working…"
 "%s 작업 중…"

 "Starts when the tasks it waits for are done."
 "기다리는 작업이 끝나면 시작합니다."

 "A draft: \\[kiai-start] starts it."
 "초안입니다. \\[kiai-start] 키로 시작합니다."

 "Request"
 "요청"

 "You"
 "나"

 "Thinking"
 "생각"

 "Plan"
 "계획"

 "More for %s"
 "%s에게 이어서 보내기"

 " \\[kiai-compose-send] send   \\[kiai-compose-abort] cancel   \\[completion-at-point] complete a field"
 " \\[kiai-compose-send] 보내기   \\[kiai-compose-abort] 취소   \\[completion-at-point] 필드 값 완성"

 "kiAI: sent to %s"
 "kiAI: %s에게 보냈습니다"

 "kiAI: gave %s to %s"
 "kiAI: %s 작업을 %s에게 맡겼습니다"

 "kiAI: plan %s"
 "kiAI: 계획 %s"

 "kiAI: comparing %s"
 "kiAI: %s 비교를 시작합니다"

 "kiAI: recorded %s"
 "kiAI: %s 항목을 기록했습니다"

 "kiAI: %s (what you wrote is kept)"
 "kiAI: %s (작성한 내용은 남아 있습니다)"

 "New task"
 "새 작업"

 "An empty Agent means the role's agent.  \\[completion-at-point] completes, \\[kiai-compose-send] creates the task"
 "Agent를 비워 두면 역할의 기본 에이전트를 씁니다.  \\[completion-at-point] 완성, \\[kiai-compose-send] 작업 만들기"

 "Question"
 "질문"

 "Design %s → implement %s → review %s   (Template: research starts with research, lead lets a lead agent split the work)"
 "설계 %s → 구현 %s → 리뷰 %s   (Template: research는 조사부터 시작, lead는 총괄 에이전트가 작업을 나눔)"

 "(none: set :test in .kiai/config.eld)"
 "(없음: .kiai/config.eld에서 :test 설정)"

 "(no report yet)"
 "(아직 보고 없음)"

 "Decision"
 "결정"

 "Issue"
 "이슈"

 "Experiment"
 "실험"

 "Research note"
 "조사 노트"

 "Note"
 "메모"

 "Kind"
 "종류"

 "State"
 "상태"

 "Title"
 "제목"

 "By"
 "작성자"

 "Date"
 "날짜"

 " [search: %s]"
 " [검색: %s]"

 "kiAI: %s has %d extensions; the board (C-c k k) asks whether to load them"
 "kiAI: %s에 확장이 %d개 있습니다. 보드(C-c k k)에서 불러올지 묻습니다"

 " %s proposes the extension %s.  Read it (edit it if you like), then \\[kiai-extension-accept] loads it, \\[kiai-extension-reject] declines it"
 " %s의 확장 제안: %s.  읽어 본 뒤(수정해도 됩니다) \\[kiai-extension-accept] 키로 불러오고, \\[kiai-extension-reject] 키로 거절합니다"

 "kiAI: ● waits for you  ◐ working  ◉ done, not seen\nmouse-1: what needs you next"
 "kiAI: ● 답변 대기  ◐ 작업 중  ◉ 완료, 미확인\nmouse-1: 다음 확인 항목으로"

 "kiAI: nothing is waiting for you%s"
 "kiAI: 기다리고 있는 항목이 없습니다%s"

 " (%d working)"
 " (%d개 작업 중)"

 "kiAI: %s %s failed%s"
 "kiAI: %s %s 실패했습니다%s"

 "kiAI: %s %s finished%s"
 "kiAI: %s %s 완료되었습니다%s"

 "  %d more (j for the next)"
 "  남은 항목 %d개 (j: 다음)"

 "kiAI: no tasks (not connected to any project)"
 "kiAI: 작업이 없습니다 (연결된 프로젝트 없음)"

 " No project is\n connected.\n\n"
 " 연결된 프로젝트가\n 없습니다.\n\n"

 " Opening a file of a project\n with .kiai connects to it.\n \\[kiai] opens the board\n"
 " .kiai가 있는 프로젝트의 파일을\n 열면 그 프로젝트에 연결됩니다.\n \\[kiai] 키로 보드 열기\n"

 "%d more (k for the board)"
 "그 밖에 %d개 (k: 보드)"

 "Other projects"
 "다른 프로젝트"

 "RET connects"
 "RET: 연결"

 "kiAI: connecting to %s…"
 "kiAI: %s에 연결하는 중…"

 "Quick question"
 "빠른 질문"

 "Run `npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp`"
 "`npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp` 실행"

 "Log in to the Codex CLI (bundled with ChatGPT.app, or `npm i -g @openai/codex`)"
 "Codex CLI에 로그인 (ChatGPT.app에 포함, 또는 `npm i -g @openai/codex`)"

 "Run `gemini` once in a terminal to log in"
 "터미널에서 `gemini`를 한 번 실행해 로그인"

 "Write a plist such as (:test \"make check\" ...)"
 "(:test \"make check\" ...) 같은 plist를 작성하세요"

 "%s is not read: write the settings in config.eld (an Emacs Lisp plist) in the same folder"
 "%s 파일은 읽지 않습니다. 같은 폴더의 config.eld(Emacs Lisp plist)에 설정을 작성하세요"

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
 ";;; sample.el --- kiAI 프로젝트 확장 예제  -*- lexical-binding: t; -*-

;; 이 폴더(.kiai/ext/)의 .el 파일은 Emacs가 이 프로젝트를 열 때
;; 불러옵니다(처음에는 불러올지 묻습니다).  평범한 Emacs Lisp입니다.
;; 에이전트도 MCP 도구 extension_write로 확장을 제안할 수 있습니다.
;; 제안은 Emacs에 표시되며, C-c C-c로 불러오기 전에는 아무 동작도 하지 않습니다.
;;
;; 훅(각 함수는 이벤트의 plist 하나를 인수로 받습니다):
;;   kiai-task-created-functions  kiai-task-done-functions  kiai-task-failed-functions
;;   kiai-memory-added-functions  kiai-compare-done-functions  kiai-permission-functions

;; 실패한 작업을 모두 이슈(issue)로 프로젝트 메모리에 기록합니다.
(add-hook 'kiai-task-failed-functions
          (lambda (event)
            (let ((task (plist-get event :task)))
              (kiai-memory-add \"issue\"
                                (concat \"작업 실패: \" (plist-get task :title))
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
 ";; 이 프로젝트의 kiAI 설정입니다. ~/.kiai/config.eld 위에 덮어씁니다.
;; Emacs Lisp plist입니다. 사용할 항목 앞의 ;;를 지우세요.
(
 ;; :test \"make check\"     ; 프로젝트의 테스트: 비교·확인·리뷰·kiai auto에서 실행
 ;; :max-parallel 4
 ;; :language en            ; en ja zh ko es fr de
 ;; :verify \"auto\"          ; 끝난 작업을 확인할 주체: auto(이 컴퓨터의 모델), 에이전트 이름, 또는 off
 ;; :auto (:merge \"ai\" :rounds 3 :remix \"auto\")  ; kiai auto: 병합을 결정하는 쪽(ai 또는 human), 수정 횟수, 계속 확인에 떨어지는 작업을 리믹스할 에이전트(이름, auto, off)
 ;; :review (:watch nil :every 10)  ; t: GitHub의 새 풀 리퀘스트를 10분마다 리뷰
 ;; :brain (:paths (\"~/Notes\") :agents (\"local\"))  ; 내 노트(읽기 전용)와 그것을 읽을 수 있는 에이전트
 ;;   :brain 에 :grow \"~/Notes/kiAI\" 를 넣으면 kiAI 가 배운 것을 그 폴더에만 덧붙입니다
 ;; :lessons (:learn t :give 3 :writer \"local\")  ; 확인에서 되돌려 보낸 내용에서 얻은 교훈: 배울지, 구현 담당에게 줄 개수, 문장으로 쓰는 에이전트(off: 확인의 말 그대로)
 ;; :roles (:architect \"claude\" :implementer \"codex\" :researcher \"gemini\" :reviewer \"claude\")
 ;; :agents (:claude (:permissions \"ask\"      ; ask: 직접 결정 / allow: 항상 허용
 ;;                   :mode \"acceptEdits\"))   ; ACP 세션 모드
 )
"

 "# Project memory\n\nDecisions, open issues, experiments, research and notes left by kiAI and its agents.\nOne Markdown file each, so they are committed and versioned with the code.\n"
 "# 프로젝트 메모리\n\nkiAI와 에이전트가 남긴 결정, 미해결 이슈, 실험, 조사, 메모입니다.\n항목마다 Markdown 파일 하나이므로 코드와 함께 커밋되고 버전이 관리됩니다.\n"

 "Stopped because kiAI restarted.  Send more to go on."
 "kiAI가 다시 시작되어 중지되었습니다.  이어서 보내면 계속합니다."

 "Could not prepare the task: %s"
 "작업을 준비하지 못했습니다: %s"

 "The changes of %s conflicted and were not merged: %s"
 "%s의 변경 사항이 충돌하여 병합되지 않았습니다: %s"

 "Could not start the agent: %s"
 "에이전트를 시작하지 못했습니다: %s"

 "The agent stopped (%s)"
 "에이전트가 중지되었습니다 (%s)"

 "Other tasks wait for this task"
 "다른 작업이 이 작업을 기다리고 있습니다"

 "The agent's process ended.  %s"
 "에이전트 프로세스가 종료되었습니다.  %s"

 "Permission"
 "권한 요청"

 "Allowed automatically: %s"
 "자동으로 허용함: %s"

 "Comparing needs at least two agents"
 "비교하려면 에이전트가 2개 이상 필요합니다"

 "Compare %s: %s"
 "비교 %s: %s"

 "Compare: %s"
 "비교: %s"

 "This task has no branch yet"
 "이 작업에는 아직 브랜치가 없습니다"

 "A task that is still working cannot be adopted"
 "아직 진행 중인 작업은 반영할 수 없습니다"

 "Adopted into %s (%s)"
 "%s에 반영됨 (%s)"

 "Adopted “%s” into %s"
 "“%s”의 변경을 %s에 반영했습니다"

 "Extension %s was loaded"
 "확장 %s: 불러왔습니다"

 "Extension %s was not loaded"
 "확장 %s: 불러오지 않았습니다"

 "kiAI %s: checking the setup"
 "kiAI %s: 설정 점검"

 " (29.1 or later is needed)"
 " (29.1 이상 필요)"

 "Startup"
 "시작 시간"

 "%s s"
 "%s초"

 "kiAI's Lisp"
 "kiAI의 Lisp"

 "Kernel and agents"
 "커널과 에이전트"

 "not found"
 "찾을 수 없음"

 "Kernel"
 "커널"

 "%s runs kiai-kernel.el"
 "%s에서 kiai-kernel.el 실행"

 "ready"
 "사용 가능"

 "This project"
 "이 프로젝트"

 "%s (its kernel is running)"
 "%s (커널 실행 중)"

 "%s (its kernel is not running yet)"
 "%s (커널이 아직 실행되지 않음)"

 "Settings"
 "설정"

 "Other"
 "기타"

 "Errors at startup"
 "시작 시 오류"

 "none"
 "없음"

 "What needs you next"
 "다음 확인 항목으로"

 "Questions waiting for you, then finished tasks you have not seen"
 "답변을 기다리는 질문, 그다음 아직 확인하지 않은 완료 작업"

 "Sidebar"
 "사이드바"

 "The agents of every connected project"
 "연결된 모든 프로젝트의 에이전트"

 "Ask about where you are, in a window from the top"
 "현재 위치에 대해 위에서 열리는 창으로 질문"

 "Go to a task..."
 "작업으로 이동..."

 "Board"
 "보드"

 "The tasks and questions of this project"
 "이 프로젝트의 작업과 질문"

 "New task..."
 "새 작업..."

 "Ask about the selection..."
 "선택 영역에 대해 질문..."

 "Plan..."
 "계획 세우기..."

 "Compare agents..."
 "에이전트 비교..."

 "Answer a question"
 "질문에 답변"

 "Search memory..."
 "메모리 검색..."

 "Record in memory..."
 "메모리에 기록..."

 "Extensions folder"
 "확장 폴더"

 "Check the setup"
 "설정 점검"

 "Open my settings"
 "내 설정 열기"

 "kiAI: bad message from kernel: %S"
 "kiAI: 커널에서 잘못된 메시지를 받았습니다: %S"

 "kiAI: %s timed out"
 "kiAI: %s 시간 초과"

 "kiAI needs a git repository"
 "kiAI에는 git 저장소가 필요합니다"

 "kiAI: the kernel did not start; see %s"
 "kiAI: 커널이 시작되지 않았습니다. 자세한 내용은 %s 참고"

 "kiAI project: "
 "kiAI 프로젝트: "

 "unavailable"
 "사용 불가"

 "needs setup"
 "설정 필요"

 "%d working"
 "%d개 작업 중"

 "No task here"
 "여기에는 작업이 없습니다"

 "No task %s"
 "%s 작업이 없습니다"

 "No tasks"
 "작업이 없습니다"

 "kiAI: started %s"
 "kiAI: %s 작업을 시작했습니다"

 "kiAI: stopped %s"
 "kiAI: %s 작업을 중지했습니다"

 "kiAI: deleted %s"
 "kiAI: %s 작업을 삭제했습니다"

 "kiAI: adopted %s as %s"
 "kiAI: %s 작업을 %s 커밋으로 반영했습니다"

 "kiAI: no changes yet"
 "kiAI: 아직 변경 사항이 없습니다"

 "Task %s has no worktree yet"
 "%s 작업에는 아직 worktree가 없습니다"

 "Copied %s"
 "복사함: %s"

 "No permission requests"
 "권한 요청이 없습니다"

 "Answer: "
 "답변: "

 "The separator line is missing"
 "구분선이 없습니다"

 "Nothing to send"
 "보낼 내용이 없습니다"

 "Write the goal below the separator"
 "구분선 아래에 목표를 쓰세요"

 "Discard this text? "
 "이 내용을 버릴까요? "

 "Comparison: "
 "비교: "

 "Prompt"
 "프롬프트"

 "No file for %s"
 "%s의 파일이 없습니다"

 "No record here"
 "여기에는 기록이 없습니다"

 "Search memory: "
 "메모리 검색: "

 "Kind (empty for all): "
 "종류(비우면 전체): "

 "Record: "
 "기록: "

 "Kind: "
 "종류: "

 "kiAI: %s proposed extension %s — review it in %s"
 "kiAI: %s의 확장 제안: %s — %s에서 확인하세요"

 "kiAI: loaded %s"
 "kiAI: %s 파일을 불러왔습니다"

 "kiAI: removed %s"
 "kiAI: %s 확장을 삭제했습니다"

 "Task: "
 "작업: "

 "Nothing here"
 "여기에는 아무것도 없습니다"

 "Not a connected project"
 "연결된 프로젝트가 아닙니다"

 "%s is not waiting for you"
 "%s에서 답변을 기다리고 있지 않습니다"

 "Write the request below the separator"
 "구분선 아래에 요청을 쓰세요"

 "Not a task"
 "작업이 아닙니다"

 "Put a .gguf model in ~/.kiai/models, or set :local (:model \"...\") in config.eld"
 "~/.kiai/models에 .gguf 모델을 두거나 config.eld에 :local (:model \"...\")을 설정하세요"

 "The model %s does not exist"
 "모델이 없습니다: %s"

 "Install llama.cpp (%s) for llama-server"
 "llama-server를 쓰려면 llama.cpp를 설치하세요 (%s)"

 "llama-server did not start in %d minutes%s; see %s"
 "llama-server가 %d분 안에 시작되지 않았습니다%s. %s 를 보세요"

 " (the computer is busy: a load of %.0f on %d cores)"
 " (컴퓨터가 바쁩니다: 부하 %.0f, 코어 %d개)"

 "llama-server stopped while it was starting. The end of %s:\n\n%s"
 "llama-server가 시작하는 도중에 멈췄습니다. %s 의 끝:\n\n%s"

 "The local model could not run (%s), so kiAI ran only the project's tests; no one read the code."
 "로컬 모델을 실행할 수 없어서(%s) kiAI는 프로젝트의 테스트만 실행했습니다. 코드는 아무도 읽지 않았습니다."

 "Local model: %d steps, read %d new tokens at %.0f/s (%d more from the cache), wrote %d at %.1f/s, %.0f s"
 "로컬 모델: %d단계, 새 토큰 %d개를 초당 %.0f개로 읽음 (캐시에서 %d개 더), %d개를 초당 %.1f개로 생성, %.0f초"

 "Local model: %s"
 "로컬 모델: %s"

 "kiAI: stopped the local model"
 "kiAI: 로컬 모델을 중지했습니다"

 "kiAI: the local model is not running"
 "kiAI: 로컬 모델이 실행 중이 아닙니다"

 "Verify"
 "검증"

 "%s found problems in %s: see %s"
 "%s이(가) %s에서 문제를 찾았습니다: %s 참고"

 "passed"
 "통과"

 "found problems"
 "문제 있음"

 "checking"
 "확인 중"

 "no verdict"
 "판정 없음"

 "named in :roles"
 ":roles에 지정됨"

 "named in :verify"
 ":verify 에서 지정"

 "runs on this computer"
 "이 컴퓨터에서 실행됨"

 "the least busy that can run"
 "실행 가능한 것 중 가장 한가함"

 "%s is busy"
 "%s은(는) 바쁨"

 "%s cannot run now"
 "%s은(는) 지금 실행할 수 없음"

 "in a session of its own"
 "별도 세션에서"

 "%d tasks at work"
 "진행 중인 작업 %d개"

 "Started: %s"
 "시작: %s"

 "Stopped by a person"
 "수동으로 중지했습니다"

 "Autopilot"
 "오토파일럿"

 "Stopped: %s"
 "중지됨: %s"

 "Opened by the kiAI autopilot (run %s)."
 "kiAI 오토파일럿이 열었습니다 (실행 %s)."

 "Opened issue %s"
 "이슈 %s을(를) 열었습니다"

 "chosen by a person"
 "수동으로 선택함"

 "No agent can work now"
 "지금 작업할 수 있는 에이전트가 없습니다"

 "Implementing: %s"
 "구현: %s"

 "The implementer stopped (%s)"
 "구현 에이전트가 중지되었습니다 (%s)"

 "The implementer changed nothing"
 "구현 에이전트가 아무것도 바꾸지 않았습니다"

 "The fix changed nothing"
 "수정으로 바뀐 것이 없습니다"

 "No agent can check the work now"
 "지금 작업을 확인할 수 있는 에이전트가 없습니다"

 "Checking: %s"
 "확인: %s"

 "The check passed (%s)"
 "확인 통과 (%s)"

 "The check found problems"
 "확인에서 문제가 발견되었습니다"

 "The check %s gave no verdict"
 "확인 %s에서 판정이 나오지 않았습니다"

 "The check %s did not finish (%s)"
 "확인 %s이(가) 끝나지 않았습니다 (%s)"

 "%s, and %d rounds of fixes are used up"
 "%s. 수정 %d회를 모두 사용했습니다"

 "Problems in %s, round %d"
 "%s의 문제 (%d회차)"

 "Found by kiAI task %s (%s) for %s."
 "kiAI 작업 %s(%s)이(가) %s에 대해 찾았습니다."

 "%s, recorded as %s; fixing, round %d"
 "%s. %s(으)로 기록하고 수정 중 (%d회차)"

 "The work does not merge cleanly into %s: %s"
 "작업을 %s에 깔끔하게 병합할 수 없습니다: %s"

 "The work has no changes against %s"
 "작업에 %s 대비 변경 사항이 없습니다"

 "Committed %s on %s"
 "%s을(를) %s에 커밋했습니다"

 "Pushed the fixes to %s"
 "수정 사항을 %s에 푸시했습니다"

 "Opened pull request %s"
 "풀 리퀘스트 %s을(를) 열었습니다"

 "Summary"
 "개요"

 "Background"
 "배경"

 "Issue %s, taken on by the kiAI autopilot (run %s): %s implemented it and %s checked it."
 "이슈 %s. kiAI 오토파일럿(실행 %s)이 맡아 %s이(가) 구현하고 %s이(가) 확인했습니다."

 "Changes"
 "변경 내용"

 "How to test"
 "테스트 방법"

 "No test command is set (:test)."
 "테스트 명령이 설정되어 있지 않습니다 (:test)."

 "Related issues"
 "관련 이슈"

 "Ready for you to merge: %s"
 "직접 병합하세요: %s"

 "No agent can judge the work now"
 "지금 작업을 판정할 수 있는 에이전트가 없습니다"

 "Judge"
 "판정"

 "Judging: %s"
 "판정: %s"

 "The judge said merge (%s)"
 "판정 결과 병합 (%s)"

 "The judge said do not merge"
 "판정 결과 병합하지 않음"

 "The judge %s gave no decision"
 "판정 %s이(가) 결정을 내리지 않았습니다"

 "Ready to merge %s into %s, but your checkout is not on it or has changes"
 "%s을(를) %s에 병합할 수 있지만, 작업 사본이 그 브랜치에 있지 않거나 변경 사항이 있습니다"

 "Merged into %s%s"
 "%s에 병합했습니다%s"

 "Autopilot %s  %s"
 "오토파일럿 %s  %s"

 "opening the issue"
 "이슈 여는 중"

 "working"
 "작업 중"

 "fixing, round %d"
 "수정 중, %d회차"

 "judging"
 "판정 중"

 "merging"
 "병합 중"

 "Goal for the autopilot: "
 "오토파일럿 목표: "

 "Agent: "
 "에이전트: "

 "kiAI: autopilot %s started: %s"
 "kiAI: 오토파일럿 %s을(를) 시작했습니다: %s"

 "Autopilot..."
 "오토파일럿..."

 "Take a goal to a merged pull request: issue, work, checks, review, merge"
 "목표를 병합된 풀 리퀘스트까지: 이슈, 작업, 확인, 리뷰, 병합"

 "Posted a review on #%d: %s"
 "#%d에 리뷰를 올렸습니다: %s"

 "Could not post the review: %s"
 "리뷰를 올리지 못했습니다: %s"

 "The review %s did not finish (%s)"
 "리뷰 %s이(가) 끝나지 않았습니다 (%s)"

 "No agent can review now"
 "지금 리뷰할 수 있는 에이전트가 없습니다"

 "The head of pull request #%d (%s) could not be fetched"
 "풀 리퀘스트 #%d의 최신 커밋(%s)을 가져오지 못했습니다"

 "Reviewing a pull request needs a GitHub origin and the GitHub CLI (gh)"
 "풀 리퀘스트를 리뷰하려면 GitHub origin과 GitHub CLI(gh)가 필요합니다"

 "Give the number of a pull request"
 "풀 리퀘스트 번호를 지정하세요"

 "Review: changes suggested"
 "리뷰: 수정 제안 있음"

 "Review: looks good"
 "리뷰: 문제 없음"


 "Judge: merge"
 "판정: 병합"

 "What each check and the judge found is posted below, as reviews."
 "각 확인과 판정의 결과는 아래에 리뷰로 올립니다."

 "Check: found problems"
 "확인: 문제 발견"

 "Check: passed"
 "확인: 통과"

 "Posted on %s: %s"
 "%s에 올렸습니다: %s"

 "By %s in kiAI (task %s)."
 "kiAI의 %s 작성 (작업 %s)."

 "kiAI: %s is reviewing #%d; the review goes on the pull request"
 "kiAI: %s이(가) #%d을(를) 리뷰하고 있습니다. 리뷰는 풀 리퀘스트에 올라갑니다"

 "Pull request number: "
 "풀 리퀘스트 번호: "

 "Review PR"
 "PR 리뷰"

 "Review Pull Request..."
 "풀 리퀘스트 리뷰..."

 "Have an agent review a pull request and comment on it"
 "에이전트에게 풀 리퀘스트를 리뷰하고 댓글을 달게 합니다"

 "The review %s gave no verdict, so nothing was posted"
 "리뷰 %s이(가) 판정을 내리지 않아 아무것도 올리지 않았습니다"
 "No test command is set (`:test` in .kiai/config.eld), so kiAI ran no tests."
 "테스트 명령이 설정되어 있지 않아(.kiai/config.eld의 `:test`) kiAI는 테스트를 실행하지 않았습니다."
 "Tests run by kiAI (`%s`): passed in %.1f s."
 "kiAI가 실행한 테스트(`%s`): %.1f초 만에 통과했습니다."
 "Tests run by kiAI (`%s`): failed (exit %d) in %.1f s."
 "kiAI가 실행한 테스트(`%s`): 실패했습니다(종료 코드 %d, %.1f초)."

 "Problems in %s: %s"
 "%s의 문제: %s"

 "The fix changed nothing; asking again, with the implementer's answer"
 "수정으로 바뀐 것이 없습니다. 구현 에이전트의 답을 붙여 다시 묻습니다"

 "Search your notes: "
 "노트 검색: "

 "Notes that match \"%s\""
 "\"%s\"와 맞는 노트"

 "No notes match."
 "맞는 노트가 없습니다."

 "No notes are set: add :brain (:paths (\"~/Notes\")) to config.eld"
 "노트가 설정되지 않았습니다: config.eld에 :brain (:paths (\"~/Notes\"))를 추가하세요"

 "Search my notes..."
 "내 노트 검색..."

 "Search your own notes (Obsidian or another folder), read only"
 "내 노트(Obsidian 또는 다른 폴더)를 검색합니다. 읽기 전용"
 "Local model: the reply ran past %d tokens and was cut off"
 "로컬 모델: 답이 %d 토큰을 넘어 잘랐습니다"
 "Remix"
 "리믹스"
 "Remix: %s fixes a copy of the work of %s at the same time (%s)"
 "리믹스: %s가 %s 작업의 사본을 동시에 고칩니다 (%s)"
 "%s stopped (%s)"
 "%s가 멈췄습니다 (%s)"
 "%s changed nothing"
 "%s는 아무것도 바꾸지 않았습니다"
 "The fix of %s changed nothing"
 "%s의 수정은 아무것도 바꾸지 않았습니다"
 "The check of %s: %s (%s)"
 "%s의 확인: %s (%s)"
 "only it passed the check"
 "이것만 확인을 통과했습니다"
 "Neither attempt can go on"
 "어느 쪽도 계속할 수 없습니다"
 "Keeping the work of %s (%s): %s"
 "%s의 작업을 남깁니다 (%s): %s"
 "Both attempts passed, and no agent can compare them now"
 "둘 다 통과했지만 지금 비교할 에이전트가 없습니다"
 "Pick"
 "비교"
 "Both attempts passed the check; comparing them: %s"
 "둘 다 확인을 통과했습니다. 비교합니다: %s"
 "%s picked it"
 "%s가 골랐습니다"
 "The comparison %s gave no answer"
 "비교 %s가 답을 내지 않았습니다"
 "comparing two attempts"
 "두 작업을 비교하는 중"
 "The work keeps falling behind %s"
 "작업이 계속 %s에 뒤처집니다"
 "Brought %s into the work, which had fallen behind"
 "뒤처진 작업에 %s를 가져왔습니다"
 "The work conflicts with %s, which moved on; %s resolves it (%s)"
 "앞서 나간 %s와 작업이 충돌합니다. %s가 해결합니다 (%s)"
 "it passed this work before"
 "전에 이 작업을 통과시켰음"
 "The judge said do not merge (%s)"
 "판정 결과 병합하지 않음 (%s)"
 "The tests failed after %s resolved the conflicts"
 "%s가 충돌을 해결한 뒤 테스트가 실패했습니다"
 "Running the tests on the work of %s"
 "%s의 작업으로 테스트를 실행하는 중"
 "%s could not resolve the conflicts"
 "%s가 충돌을 해결하지 못했습니다"
 "%s resolved the conflicts in %s"
 "%s가 %s의 충돌을 해결했습니다"
 "The work conflicts with %s, which moved on; %s, on this computer, resolves it (%s)"
 "앞서 나간 %s와 작업이 충돌합니다. 이 컴퓨터의 %s가 해결합니다 (%s)"
 "Resolve"
 "해결"
 "it passed the check first"
 "먼저 확인을 통과했습니다"
 "The tests of %s failed; fixing, round %d"
 "%s의 테스트가 실패했습니다. 수정 중 (%d회차)"
 "Problems in the work of %s, recorded as %s; fixing, round %d"
 "%s의 작업에 문제. %s(으)로 기록하고 수정 중 (%d회차)"
 "%s used up its %d rounds of fixes"
 "%s가 %d회의 수정을 모두 썼습니다"
 "%s; fixing, round %d"
 "%s. 수정 중 (%d회차)"
 "The work has no check that passed"
 "이 작업에는 통과한 확인이 없습니다"
 "The check passed; waiting for the judge"
 "확인을 통과했습니다. 판정을 기다리는 중"
 "The judge said do not merge; waiting for the check"
 "판정 결과 병합하지 않음. 확인을 기다리는 중"
 "The tests failed"
 "테스트가 실패했습니다"
 "The tests failed (%s)"
 "테스트가 실패했습니다 (%s)"
 "The tests passed (%s)"
 "테스트를 통과했습니다 (%s)"
 "%s did not pass, and the other attempt did"
 "%s는 확인을 통과하지 못했고, 다른 시도가 통과했습니다"
 "The agent did not start in time; starting it again"
 "에이전트가 제시간에 시작되지 않아 다시 시작하고 있습니다"
 "kiAI journal, %s"
 "kiAI 기록 (%s)"
 "kiAI writes here what happened in this project: one comment each time `kiai` runs, and when a batch of `kiai auto` has ended. Leave it open."
 "이 프로젝트에서 일어난 일을 kiAI가 여기에 적습니다. `kiai`를 실행할 때마다, 그리고 `kiai auto`의 한 묶음이 끝날 때마다 댓글을 하나씩 남깁니다. 닫지 말고 두세요."
 "Journal: written, not recorded (a dry run)"
 "기록: 썼지만 남기지 않았습니다 (시험 실행)"
 "Journal: could not record it: %s"
 "기록: 남기지 못했습니다: %s"
 "Journal: recorded in %s"
 "기록: %s에 남겼습니다"
 "_Written by %s on this computer from the facts below, which kiAI gathered._"
 "_kiAI가 모은 아래 사실을 바탕으로 이 컴퓨터의 %s이(가) 썼습니다._"
 "Journal"
 "기록"
 "Nothing happened since %s."
 "%s 이후로 아무 일도 없었습니다."
 "(on this computer: no cloud tokens)"
 "(이 컴퓨터에서: 클라우드 토큰을 쓰지 않음)"
 "Tokens"
 "토큰"
 "%d for `kiai auto` to take on; %d of them smaller points from checks."
 "`kiai auto`가 맡을 것은 %d건이고, 그중 %d건은 확인에서 나온 작은 점입니다."
 "Open issues (%d)"
 "열린 이슈 (%d)"
 "Commits (%d)"
 "커밋 (%d)"
 "Stopped by a person (%d)"
 "사람이 멈춘 것 (%d)"
 "Under way (%d)"
 "진행 중 (%d)"
 "Waiting for a person (%d)"
 "사람을 기다리는 것 (%d)"
 "Merged (%d)"
 "병합됨 (%d)"
 "From %s to %s."
 "%s부터 %s까지."
 "Until %s."
 "%s까지."
 "%d rounds of fixes, %.0f min"
 "수정 %d회, %.0f분"
 "Merged into %s by the kiAI autopilot (run %s)."
 "%s에 병합했습니다 (kiAI 오토파일럿, 실행 %s)."
 "Smaller points, for later: %s"
 "나중에 볼 작은 점: %s"
 "Could not record the smaller points: %s"
 "작은 점을 기록하지 못했습니다: %s"
 "Listed by kiAI task %s (%s), whose check passed the work of %s: they did not hold up its merge."
 "kiAI 작업 %s (%s)이(가) 적었습니다. 이 확인은 %s의 작업을 통과시켰으며, 이 점들 때문에 병합을 막지는 않았습니다."
 "Follow-ups from %s"
 "%s의 나중에 볼 작은 점"
 "Waiting for its turn: %s"
 "차례를 기다리는 중: %s"
 "Kept the lines that this work and %s both added (%s)"
 "이 작업과 %s가 모두 줄을 추가하기만 해서 둘 다 남겼습니다 (%s)"
 "%s hit its usage limit and rests until %s; checking again"
 "%s가 사용량 한도에 도달해 %s까지 쉬게 하고 다시 확인합니다"
 "The check %s did not finish (%s); checking again"
 "확인 %s이(가) 끝나지 않았습니다 (%s). 다시 확인합니다"
 "%s hit its usage limit and rests until %s; judging again"
 "%s가 사용량 한도에 도달해 %s까지 쉬게 하고 다시 판정합니다"
 "The judge %s did not finish (%s); judging again"
 "판정 %s이(가) 끝나지 않았습니다 (%s). 다시 판정합니다"
 "The agent shell of %s.  One line, one action: help lists the lines."
 "%s의 에이전트 셸. 한 줄에 동작 하나: help 를 입력하면 쓸 수 있는 줄이 나옵니다."
 "Agent shell"
 "에이전트 셸"
 "One short line per action: a task for an agent, an issue for the autopilot, a search"
 "한 줄에 동작 하나: 에이전트에게 줄 작업, 오토파일럿에 넘길 이슈, 검색"

 "Lesson"
 "교훈"

 "Lessons for kiAI's agents on every project: one a line, as - lesson"
 "모든 프로젝트에서 kiAI 에이전트에게 알리는 교훈: 한 줄에 하나씩, - 교훈 형식으로"

 "kiAI lessons, %s"
 "kiAI 교훈 (%s)"

 "Learned a lesson from what was sent back: %s"
 "되돌려 보낸 내용에서 교훈을 기록했습니다: %s"

 "Lesson: "
 "교훈: "

 "Lesson for all your projects: "
 "모든 프로젝트를 위한 교훈: "
 "No plan B: the last %d in this project were not kept (`kiai stats')"
 "플랜 B를 시작하지 않습니다: 이 프로젝트에서 최근 %d번 모두 채택되지 않았습니다(`kiai stats')"
 "%s changed nothing in the copy of the work"
 "%s이(가) 작업 사본에서 아무것도 바꾸지 않았습니다"
 "(this computer)"
 "(이 컴퓨터)"
 "kiAI command (C-g to leave): "
 "kiAI 명령 (C-g로 나가기): "
 "No kiAI command on %s"
 "%s에는 kiAI 명령이 없습니다"
 "This task"
 "이 작업"
 "Open"
 "열기"
 "Peek"
 "미리 보기"
 "Send more"
 "이어서 보내기"
 "Diff"
 "차이"
 "Start or resume"
 "시작 또는 재개"
 "Stop"
 "멈추기"
 "Adopt into this branch"
 "이 브랜치에 받아들이기"
 "Delete"
 "삭제"
 "Look"
 "보기"
 "Refresh"
 "새로 고침"
 "Ask"
 "묻기"
 "Explain this"
 "이것을 설명"
 "Find bugs here"
 "여기의 버그 찾기"
 "Write tests for this"
 "이것의 테스트 작성")

(provide 'kiai-i18n-ko)
;;; kiai-i18n-ko.el ends here
