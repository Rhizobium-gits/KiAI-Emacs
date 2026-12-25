;;; kiai-i18n-de.el --- German messages for kiAI Emacs  -*- lexical-binding: t; -*-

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
;; German.  A missing pair shows the English.  `%s' and the other
;; format specs must stay in the same order.

;;; Code:

(require 'kiai-i18n)

(kiai-i18n-define de
 "kiAI: disconnected from %s (%s)"
 "kiAI: Verbindung zu %s getrennt (%s)"

 "kiAI: %s asks: %s  (%s to answer)"
 "kiAI: %s fragt: %s  (%s zum Antworten)"

 "%s is waiting for you"
 "%s wartet auf Sie"

 "Waits for you"
 "Wartet auf Sie"

 "Working"
 "In Arbeit"

 "Queued"
 "In Warteschlange"

 "Done, not seen"
 "Fertig, ungesehen"

 "Failed, not seen"
 "Fehlgeschlagen, ungesehen"

 "Seen"
 "Gesehen"

 "%s finished"
 "%s ist fertig"

 "%s failed"
 "%s ist fehlgeschlagen"

 "Draft"
 "Entwurf"

 "Needs you"
 "Aktion nötig"

 "Done"
 "Fertig"

 "Failed"
 "Fehlgeschlagen"

 "Stopped"
 "Gestoppt"

 "Testing"
 "Wird getestet"

 "General"
 "Allgemein"

 "Design"
 "Design"

 "Implement"
 "Implementierung"

 "Research"
 "Recherche"

 "Review"
 "Review"

 "Lead"
 "Leitung"

 " \\[kiai-dispatch] every command  \\[kiai-visit] open  \\[kiai-toggle-peek] peek  \\[kiai-new-task] task  \\[kiai-autopilot] autopilot  \\[kiai-answer] answer  \\[kiai-send] send more"
 " \\[kiai-dispatch] alle Befehle  \\[kiai-visit] öffnen  \\[kiai-toggle-peek] Vorschau  \\[kiai-new-task] Aufgabe  \\[kiai-autopilot] Autopilot  \\[kiai-answer] antworten  \\[kiai-send] nachsenden"

 "Memory"
 "Gedächtnis"

 "Compare"
 "Vergleich"

 "   (\\[kiai-memory] list  \\[kiai-memory-search] search)"
 "   (\\[kiai-memory] Liste  \\[kiai-memory-search] suchen)"

 "Needs you (%d)"
 "Aktion nötig (%d)"

 "No tasks yet.\n\n  \\[kiai-plan]  plan: turn a goal into design → implement → review tasks, run in order\n  \\[kiai-new-task]  task: give one job to one agent\n  \\[kiai-compare]  compare: give the same request to several agents, side by side\n"
 "Noch keine Aufgaben.\n\n  \\[kiai-plan]  Plan: ein Ziel in Aufgaben Design → Implementierung → Review aufteilen, nacheinander ausgeführt\n  \\[kiai-new-task]  Aufgabe: eine Arbeit an einen Agenten geben\n  \\[kiai-compare]  Vergleich: dieselbe Anfrage an mehrere Agenten geben, nebeneinander\n"

 "Tasks"
 "Aufgaben"

 "Compare %s  %s  %s%s"
 "Vergleich %s  %s  %s%s"

 "Plan %s  %s"
 "Plan %s  %s"

 "From %s"
 "Von %s"

 " \\[kiai-send] send more  \\[kiai-diff] diff  \\[kiai-cancel] stop  \\[kiai-start] restart  \\[kiai-adopt] adopt  \\[kiai-answer] answer  \\[kiai-toggle-entry] fold  \\[kiai] board"
 " \\[kiai-send] nachsenden  \\[kiai-diff] Diff  \\[kiai-cancel] stoppen  \\[kiai-start] neu starten  \\[kiai-adopt] übernehmen  \\[kiai-answer] antworten  \\[kiai-toggle-entry] einklappen  \\[kiai] Übersicht"

 "This task was deleted."
 "Diese Aufgabe wurde gelöscht."

 "   \\[kiai-answer] to answer"
 "   \\[kiai-answer] zum Antworten"

 "%s is working…"
 "%s arbeitet…"

 "Starts when the tasks it waits for are done."
 "Startet, sobald die Aufgaben fertig sind, auf die sie wartet."

 "A draft: \\[kiai-start] starts it."
 "Ein Entwurf: \\[kiai-start] startet ihn."

 "Request"
 "Anfrage"

 "You"
 "Sie"

 "Thinking"
 "Denkprozess"

 "Plan"
 "Plan"

 "More for %s"
 "Nachtrag für %s"

 " \\[kiai-compose-send] send   \\[kiai-compose-abort] cancel   \\[completion-at-point] complete a field"
 " \\[kiai-compose-send] senden   \\[kiai-compose-abort] abbrechen   \\[completion-at-point] Feld vervollständigen"

 "kiAI: sent to %s"
 "kiAI: an %s gesendet"

 "kiAI: gave %s to %s"
 "kiAI: %s an %s übergeben"

 "kiAI: plan %s"
 "kiAI: Plan %s"

 "kiAI: comparing %s"
 "kiAI: Vergleich %s gestartet"

 "kiAI: recorded %s"
 "kiAI: %s festgehalten"

 "kiAI: %s (what you wrote is kept)"
 "kiAI: %s (Ihr Text bleibt erhalten)"

 "New task"
 "Neue Aufgabe"

 "An empty Agent means the role's agent.  \\[completion-at-point] completes, \\[kiai-compose-send] creates the task"
 "Ist Agent leer, wird der Agent der Rolle verwendet.  \\[completion-at-point] vervollständigt, \\[kiai-compose-send] erstellt die Aufgabe"

 "Question"
 "Frage"

 "Design %s → implement %s → review %s   (Template: research starts with research, lead lets a lead agent split the work)"
 "Design %s → Implementierung %s → Review %s   (Template: research beginnt mit Recherche, lead lässt einen leitenden Agenten die Arbeit aufteilen)"

 "(none: set :test in .kiai/config.eld)"
 "(keiner: :test in .kiai/config.eld setzen)"

 "(no report yet)"
 "(noch kein Bericht)"

 "Decision"
 "Entscheidung"

 "Issue"
 "Problem"

 "Experiment"
 "Experiment"

 "Research note"
 "Recherchenotiz"

 "Note"
 "Notiz"

 "Kind"
 "Art"

 "State"
 "Status"

 "Title"
 "Titel"

 "By"
 "Von"

 "Date"
 "Datum"

 " [search: %s]"
 " [Suche: %s]"

 "kiAI: %s has %d extensions; the board (C-c k k) asks whether to load them"
 "kiAI: %s hat %d Erweiterungen; die Übersicht (C-c k k) fragt, ob sie geladen werden sollen"

 " %s proposes the extension %s.  Read it (edit it if you like), then \\[kiai-extension-accept] loads it, \\[kiai-extension-reject] declines it"
 " %s schlägt die Erweiterung %s vor.  Lesen Sie sie (gern auch bearbeiten), dann lädt \\[kiai-extension-accept] sie, \\[kiai-extension-reject] lehnt sie ab"

 "kiAI: ● waits for you  ◐ working  ◉ done, not seen\nmouse-1: what needs you next"
 "kiAI: ● wartet auf Sie  ◐ in Arbeit  ◉ fertig, ungesehen\nmouse-1: zum nächsten offenen Punkt"

 "kiAI: nothing is waiting for you%s"
 "kiAI: nichts wartet auf Sie%s"

 " (%d working)"
 " (%d in Arbeit)"

 "kiAI: %s %s failed%s"
 "kiAI: %s %s ist fehlgeschlagen%s"

 "kiAI: %s %s finished%s"
 "kiAI: %s %s ist fertig%s"

 "  %d more (j for the next)"
 "  %d weitere (j für die nächste)"

 "kiAI: no tasks (not connected to any project)"
 "kiAI: keine Aufgaben (mit keinem Projekt verbunden)"

 " No project is\n connected.\n\n"
 " Kein Projekt ist\n verbunden.\n\n"

 " Opening a file of a project\n with .kiai connects to it.\n \\[kiai] opens the board\n"
 " Das Öffnen einer Datei eines\n Projekts mit .kiai verbindet es.\n \\[kiai] öffnet die Übersicht\n"

 "%d more (k for the board)"
 "%d weitere (k für die Übersicht)"

 "Other projects"
 "Andere Projekte"

 "RET connects"
 "RET verbindet"

 "kiAI: connecting to %s…"
 "kiAI: verbinde mit %s…"

 "Quick question"
 "Kurze Frage"

 "Run `npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp`"
 "Führen Sie `npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp` aus"

 "Log in to the Codex CLI (bundled with ChatGPT.app, or `npm i -g @openai/codex`)"
 "Bei der Codex CLI anmelden (in ChatGPT.app enthalten, oder `npm i -g @openai/codex`)"

 "Run `gemini` once in a terminal to log in"
 "Führen Sie `gemini` einmal in einem Terminal aus, um sich anzumelden"

 "Write a plist such as (:test \"make check\" ...)"
 "Schreiben Sie eine plist wie (:test \"make check\" ...)"

 "%s is not read: write the settings in config.eld (an Emacs Lisp plist) in the same folder"
 "%s wird nicht gelesen: Schreiben Sie die Einstellungen in config.eld (eine Emacs-Lisp-plist) im selben Ordner"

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
 ";;; sample.el --- Beispiel für eine kiAI-Projekterweiterung  -*- lexical-binding: t; -*-

;; Die .el-Dateien in diesem Ordner (.kiai/ext/) werden geladen, wenn Emacs
;; dieses Projekt öffnet (beim ersten Mal werden Sie gefragt).  Es ist
;; gewöhnliches Emacs Lisp.  Auch Agenten können Erweiterungen vorschlagen,
;; mit dem MCP-Werkzeug extension_write: Ein Vorschlag wird in Emacs
;; angezeigt und tut nichts, bis Sie ihn mit C-c C-c laden.
;;
;; Hooks (jede Funktion erhält ein Argument, die plist des Ereignisses):
;;   kiai-task-created-functions  kiai-task-done-functions  kiai-task-failed-functions
;;   kiai-memory-added-functions  kiai-compare-done-functions  kiai-permission-functions

;; Jede fehlgeschlagene Aufgabe als Problem im Projektgedächtnis festhalten.
(add-hook 'kiai-task-failed-functions
          (lambda (event)
            (let ((task (plist-get event :task)))
              (kiai-memory-add \"issue\"
                                (concat \"Aufgabe fehlgeschlagen: \" (plist-get task :title))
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
 ";; kiAI-Einstellungen für dieses Projekt, über ~/.kiai/config.eld gelegt.
;; Eine Emacs-Lisp-plist: Entfernen Sie das ;; vor dem, was Sie nutzen.
(
 ;; :test \"make check\"     ; die Tests des Projekts: laufen bei Vergleichen, Prüfungen, Reviews und kiai auto
 ;; :max-parallel 4
 ;; :language en            ; en ja zh ko es fr de
 ;; :verify \"auto\"          ; wer fertige Arbeit prüft: auto (das Modell auf diesem Computer), ein Agent oder off
 ;; :auto (:merge \"ai\" :rounds 3 :remix \"auto\")  ; kiai auto: wer über das Zusammenführen entscheidet (ai oder human), Korrekturrunden, wer Arbeit remixt, die immer wieder durchfällt (ein Agent, auto oder off)
 ;; :review (:watch nil :every 10)  ; t: neue Pull Requests auf GitHub alle 10 Minuten reviewen
 ;; :brain (:paths (\"~/Notes\") :agents (\"local\"))  ; deine Notizen, nur lesend, für diese Agenten
 ;;   mit :grow \"~/Notes/kiAI\" in :brain hängt kiAI das Gelernte an diesen Ordner an, und nur dort
 ;; :lessons (:learn t :give 3 :writer \"local\")  ; Lehren aus dem, was Prüfungen zurückgaben: ob gelernt wird, wie viele ein Implementierer bekommt, wer sie formuliert (off: die Worte der Prüfung)
 ;; :roles (:architect \"claude\" :implementer \"codex\" :researcher \"gemini\" :reviewer \"claude\")
 ;; :agents (:claude (:permissions \"ask\"      ; ask: Sie entscheiden / allow: immer
 ;;                   :mode \"acceptEdits\"))   ; ACP-Sitzungsmodus
 )
"

 "# Project memory\n\nDecisions, open issues, experiments, research and notes left by kiAI and its agents.\nOne Markdown file each, so they are committed and versioned with the code.\n"
 "# Projektgedächtnis\n\nEntscheidungen, offene Probleme, Experimente, Recherchen und Notizen von kiAI und seinen Agenten.\nJe Eintrag eine Markdown-Datei, damit sie mit dem Code committet und versioniert werden.\n"

 "Stopped because kiAI restarted.  Send more to go on."
 "Gestoppt, weil kiAI neu gestartet wurde.  Senden Sie eine Nachricht, um fortzufahren."

 "Could not prepare the task: %s"
 "Die Aufgabe konnte nicht vorbereitet werden: %s"

 "The changes of %s conflicted and were not merged: %s"
 "Die Änderungen von %s stehen in Konflikt und wurden nicht zusammengeführt: %s"

 "Could not start the agent: %s"
 "Der Agent konnte nicht gestartet werden: %s"

 "The agent stopped (%s)"
 "Der Agent wurde beendet (%s)"

 "Other tasks wait for this task"
 "Andere Aufgaben warten auf diese Aufgabe"

 "The agent's process ended.  %s"
 "Der Prozess des Agenten wurde beendet.  %s"

 "Permission"
 "Berechtigung"

 "Allowed automatically: %s"
 "Automatisch erlaubt: %s"

 "Comparing needs at least two agents"
 "Für einen Vergleich sind mindestens zwei Agenten nötig"

 "Compare %s: %s"
 "Vergleich %s: %s"

 "Compare: %s"
 "Vergleich: %s"

 "This task has no branch yet"
 "Diese Aufgabe hat noch keinen Branch"

 "A task that is still working cannot be adopted"
 "Eine Aufgabe, die noch läuft, kann nicht übernommen werden"

 "Adopted into %s (%s)"
 "In %s übernommen (%s)"

 "Adopted “%s” into %s"
 "„%s“ in %s übernommen"

 "Extension %s was loaded"
 "Erweiterung %s wurde geladen"

 "Extension %s was not loaded"
 "Erweiterung %s wurde nicht geladen"

 "kiAI %s: checking the setup"
 "kiAI %s: Prüfung der Einrichtung"

 " (29.1 or later is needed)"
 " (29.1 oder neuer erforderlich)"

 "Startup"
 "Startzeit"

 "%s s"
 "%s s"

 "kiAI's Lisp"
 "Lisp von kiAI"

 "Kernel and agents"
 "Kernel und Agenten"

 "not found"
 "nicht gefunden"

 "Kernel"
 "Kernel"

 "%s runs kiai-kernel.el"
 "%s führt kiai-kernel.el aus"

 "ready"
 "bereit"

 "This project"
 "Dieses Projekt"

 "%s (its kernel is running)"
 "%s (sein Kernel läuft)"

 "%s (its kernel is not running yet)"
 "%s (sein Kernel läuft noch nicht)"

 "Settings"
 "Einstellungen"

 "Other"
 "Sonstiges"

 "Errors at startup"
 "Fehler beim Start"

 "none"
 "keine"

 "What needs you next"
 "Nächster offener Punkt"

 "Questions waiting for you, then finished tasks you have not seen"
 "Fragen, die auf Sie warten, dann fertige Aufgaben, die Sie noch nicht gesehen haben"

 "Sidebar"
 "Seitenleiste"

 "The agents of every connected project"
 "Die Agenten aller verbundenen Projekte"

 "Ask about where you are, in a window from the top"
 "Zur aktuellen Stelle fragen, in einem Fenster von oben"

 "Go to a task..."
 "Zu einer Aufgabe..."

 "Board"
 "Übersicht"

 "The tasks and questions of this project"
 "Die Aufgaben und Fragen dieses Projekts"

 "New task..."
 "Neue Aufgabe..."

 "Ask about the selection..."
 "Zur Auswahl fragen..."

 "Plan..."
 "Planen..."

 "Compare agents..."
 "Agenten vergleichen..."

 "Answer a question"
 "Eine Frage beantworten"

 "Search memory..."
 "Gedächtnis durchsuchen..."

 "Record in memory..."
 "Im Gedächtnis festhalten..."

 "Extensions folder"
 "Ordner für Erweiterungen"

 "Check the setup"
 "Einrichtung prüfen"

 "Open my settings"
 "Meine Einstellungen öffnen"

 "kiAI: bad message from kernel: %S"
 "kiAI: ungültige Nachricht vom Kernel: %S"

 "kiAI: %s timed out"
 "kiAI: Zeitüberschreitung bei %s"

 "kiAI needs a git repository"
 "kiAI braucht ein Git-Repository"

 "kiAI: the kernel did not start; see %s"
 "kiAI: Der Kernel ist nicht gestartet; siehe %s"

 "kiAI project: "
 "kiAI-Projekt: "

 "unavailable"
 "nicht verfügbar"

 "needs setup"
 "Einrichtung nötig"

 "%d working"
 "%d in Arbeit"

 "No task here"
 "Hier ist keine Aufgabe"

 "No task %s"
 "Keine Aufgabe %s"

 "No tasks"
 "Keine Aufgaben"

 "kiAI: started %s"
 "kiAI: %s gestartet"

 "kiAI: stopped %s"
 "kiAI: %s gestoppt"

 "kiAI: deleted %s"
 "kiAI: %s gelöscht"

 "kiAI: adopted %s as %s"
 "kiAI: %s als %s übernommen"

 "kiAI: no changes yet"
 "kiAI: noch keine Änderungen"

 "Task %s has no worktree yet"
 "Aufgabe %s hat noch keinen Worktree"

 "Copied %s"
 "%s kopiert"

 "No permission requests"
 "Keine Berechtigungsanfragen"

 "Answer: "
 "Antwort: "

 "The separator line is missing"
 "Die Trennlinie fehlt"

 "Nothing to send"
 "Nichts zu senden"

 "Write the goal below the separator"
 "Schreiben Sie das Ziel unter die Trennlinie"

 "Discard this text? "
 "Diesen Text verwerfen? "

 "Comparison: "
 "Vergleich: "

 "Prompt"
 "Prompt"

 "No file for %s"
 "Keine Datei für %s"

 "No record here"
 "Hier ist kein Eintrag"

 "Search memory: "
 "Gedächtnis durchsuchen: "

 "Kind (empty for all): "
 "Art (leer für alle): "

 "Record: "
 "Eintrag: "

 "Kind: "
 "Art: "

 "kiAI: %s proposed extension %s — review it in %s"
 "kiAI: %s schlägt die Erweiterung %s vor – prüfen Sie sie in %s"

 "kiAI: loaded %s"
 "kiAI: %s geladen"

 "kiAI: removed %s"
 "kiAI: %s entfernt"

 "Task: "
 "Aufgabe: "

 "Nothing here"
 "Hier ist nichts"

 "Not a connected project"
 "Kein verbundenes Projekt"

 "%s is not waiting for you"
 "%s wartet nicht auf Sie"

 "Write the request below the separator"
 "Schreiben Sie die Anfrage unter die Trennlinie"

 "Not a task"
 "Das ist keine Aufgabe"

 "Put a .gguf model in ~/.kiai/models, or set :local (:model \"...\") in config.eld"
 "Legen Sie ein .gguf-Modell in ~/.kiai/models ab oder setzen Sie :local (:model \"...\") in config.eld"

 "The model %s does not exist"
 "Das Modell %s existiert nicht"

 "Install llama.cpp (%s) for llama-server"
 "Installieren Sie llama.cpp (%s) für llama-server"

 "llama-server did not start in %d minutes%s; see %s"
 "llama-server ist nicht in %d Minuten gestartet%s; siehe %s"

 " (the computer is busy: a load of %.0f on %d cores)"
 " (der Computer ist ausgelastet: Last %.0f auf %d Kernen)"

 "llama-server stopped while it was starting. The end of %s:\n\n%s"
 "llama-server hat beim Starten aufgehört. Das Ende von %s:\n\n%s"

 "The local model could not run (%s), so kiAI ran only the project's tests; no one read the code."
 "Das lokale Modell konnte nicht laufen (%s), daher hat kiAI nur die Tests des Projekts ausgeführt; niemand hat den Code gelesen."

 "Local model: %d steps, read %d new tokens at %.0f/s (%d more from the cache), wrote %d at %.1f/s, %.0f s"
 "Lokales Modell: %d Schritte, %d neue Token mit %.0f/s gelesen (%d weitere aus dem Cache), %d mit %.1f/s geschrieben, %.0f s"

 "Local model: %s"
 "Lokales Modell: %s"

 "kiAI: stopped the local model"
 "kiAI: lokales Modell gestoppt"

 "kiAI: the local model is not running"
 "kiAI: das lokale Modell läuft nicht"

 "Verify"
 "Prüfen"

 "%s found problems in %s: see %s"
 "%s hat in %s Probleme gefunden: siehe %s"

 "passed"
 "bestanden"

 "found problems"
 "Probleme gefunden"

 "checking"
 "wird geprüft"

 "no verdict"
 "kein Ergebnis"

 "named in :roles"
 "in :roles angegeben"

 "named in :verify"
 "in :verify genannt"

 "runs on this computer"
 "läuft auf diesem Computer"

 "the least busy that can run"
 "am wenigsten ausgelastet unter den lauffähigen"

 "%s is busy"
 "%s ist ausgelastet"

 "%s cannot run now"
 "%s kann gerade nicht laufen"

 "in a session of its own"
 "in einer eigenen Sitzung"

 "%d tasks at work"
 "%d Aufgaben in Arbeit"

 "Started: %s"
 "Gestartet: %s"

 "Stopped by a person"
 "Manuell gestoppt"

 "Autopilot"
 "Autopilot"

 "Stopped: %s"
 "Gestoppt: %s"

 "Opened by the kiAI autopilot (run %s)."
 "Vom kiAI-Autopiloten eröffnet (Lauf %s)."

 "Opened issue %s"
 "Issue %s eröffnet"

 "chosen by a person"
 "manuell gewählt"

 "No agent can work now"
 "Gerade kann kein Agent arbeiten"

 "Implementing: %s"
 "Implementierung: %s"

 "The implementer stopped (%s)"
 "Der implementierende Agent wurde beendet (%s)"

 "The implementer changed nothing"
 "Der implementierende Agent hat nichts geändert"

 "The fix changed nothing"
 "Die Korrektur hat nichts geändert"

 "No agent can check the work now"
 "Gerade kann kein Agent die Arbeit prüfen"

 "Checking: %s"
 "Prüfung: %s"

 "The check passed (%s)"
 "Prüfung bestanden (%s)"

 "The check found problems"
 "Die Prüfung hat Probleme gefunden"

 "The check %s gave no verdict"
 "Die Prüfung %s hat kein Ergebnis geliefert"

 "The check %s did not finish (%s)"
 "Die Prüfung %s wurde nicht abgeschlossen (%s)"

 "%s, and %d rounds of fixes are used up"
 "%s, und die %d Korrekturrunden sind aufgebraucht"

 "Problems in %s, round %d"
 "Probleme in %s, Runde %d"

 "Found by kiAI task %s (%s) for %s."
 "Gefunden von kiAI-Aufgabe %s (%s) für %s."

 "%s, recorded as %s; fixing, round %d"
 "%s, erfasst als %s; Korrektur, Runde %d"

 "The work does not merge cleanly into %s: %s"
 "Die Arbeit lässt sich nicht sauber in %s zusammenführen: %s"

 "The work has no changes against %s"
 "Die Arbeit hat keine Änderungen gegenüber %s"

 "Committed %s on %s"
 "%s auf %s committet"

 "Pushed the fixes to %s"
 "Korrekturen nach %s gepusht"

 "Opened pull request %s"
 "Pull Request %s eröffnet"

 "Summary"
 "Zusammenfassung"

 "Background"
 "Hintergrund"

 "Issue %s, taken on by the kiAI autopilot (run %s): %s implemented it and %s checked it."
 "Issue %s, übernommen vom kiAI-Autopiloten (Lauf %s): %s hat es implementiert und %s hat es geprüft."

 "Changes"
 "Änderungen"

 "How to test"
 "Testanleitung"

 "No test command is set (:test)."
 "Kein Testbefehl gesetzt (:test)."

 "Related issues"
 "Zugehörige Issues"

 "Ready for you to merge: %s"
 "Bereit zum Zusammenführen durch Sie: %s"

 "No agent can judge the work now"
 "Gerade kann kein Agent über die Arbeit entscheiden"

 "Judge"
 "Entscheidung"

 "Judging: %s"
 "Entscheidung: %s"

 "The judge said merge (%s)"
 "Entscheidung: zusammenführen (%s)"

 "The judge said do not merge"
 "Entscheidung: nicht zusammenführen"

 "The judge %s gave no decision"
 "Die Entscheidung %s hat kein Ergebnis geliefert"

 "Ready to merge %s into %s, but your checkout is not on it or has changes"
 "%s kann in %s zusammengeführt werden, aber Ihre Arbeitskopie ist nicht auf diesem Branch oder hat Änderungen"

 "Merged into %s%s"
 "In %s zusammengeführt%s"

 "Autopilot %s  %s"
 "Autopilot %s  %s"

 "opening the issue"
 "Issue wird eröffnet"

 "working"
 "in Arbeit"

 "fixing, round %d"
 "Korrektur, Runde %d"

 "judging"
 "wird entschieden"

 "merging"
 "wird zusammengeführt"

 "Goal for the autopilot: "
 "Ziel für den Autopiloten: "

 "Agent: "
 "Agent: "

 "kiAI: autopilot %s started: %s"
 "kiAI: Autopilot %s gestartet: %s"

 "Autopilot..."
 "Autopilot..."

 "Take a goal to a merged pull request: issue, work, checks, review, merge"
 "Ein Ziel bis zum zusammengeführten Pull Request: Issue, Arbeit, Prüfungen, Review, Zusammenführen"

 "Posted a review on #%d: %s"
 "Review zu #%d veröffentlicht: %s"

 "Could not post the review: %s"
 "Das Review konnte nicht veröffentlicht werden: %s"

 "The review %s did not finish (%s)"
 "Das Review %s wurde nicht fertig (%s)"

 "No agent can review now"
 "Gerade kann kein Agent ein Review machen"

 "The head of pull request #%d (%s) could not be fetched"
 "Der Stand von Pull Request #%d (%s) konnte nicht geholt werden"

 "Reviewing a pull request needs a GitHub origin and the GitHub CLI (gh)"
 "Für das Review eines Pull Requests braucht es einen GitHub-origin und die GitHub CLI (gh)"

 "Give the number of a pull request"
 "Gib die Nummer eines Pull Requests an"

 "Review: changes suggested"
 "Review: Änderungen empfohlen"

 "Review: looks good"
 "Review: sieht gut aus"


 "Judge: merge"
 "Entscheidung: zusammenführen"

 "What each check and the judge found is posted below, as reviews."
 "Was jede Prüfung und die Entscheidung gefunden haben, steht unten als Reviews."

 "Check: found problems"
 "Prüfung: Probleme gefunden"

 "Check: passed"
 "Prüfung: bestanden"

 "Posted on %s: %s"
 "Veröffentlicht auf %s: %s"

 "By %s in kiAI (task %s)."
 "Von %s in kiAI (Aufgabe %s)."

 "kiAI: %s is reviewing #%d; the review goes on the pull request"
 "kiAI: %s reviewt #%d; das Review erscheint im Pull Request"

 "Pull request number: "
 "Nummer des Pull Requests: "

 "Review PR"
 "PR-Review"

 "Review Pull Request..."
 "Pull Request reviewen..."

 "Have an agent review a pull request and comment on it"
 "Einen Agenten einen Pull Request reviewen und kommentieren lassen"

 "The review %s gave no verdict, so nothing was posted"
 "Das Review %s hat kein Ergebnis geliefert, also wurde nichts veröffentlicht"
 "No test command is set (`:test` in .kiai/config.eld), so kiAI ran no tests."
 "Es ist kein Testbefehl gesetzt (`:test` in .kiai/config.eld), daher hat kiAI keine Tests ausgeführt."
 "Tests run by kiAI (`%s`): passed in %.1f s."
 "Von kiAI ausgeführte Tests (`%s`): bestanden in %.1f s."
 "Tests run by kiAI (`%s`): failed (exit %d) in %.1f s."
 "Von kiAI ausgeführte Tests (`%s`): fehlgeschlagen (Exit %d) in %.1f s."

 "Problems in %s: %s"
 "Probleme in %s: %s"

 "The fix changed nothing; asking again, with the implementer's answer"
 "Die Korrektur hat nichts geändert; erneute Anfrage mit der Antwort des implementierenden Agenten"

 "Search your notes: "
 "Notizen durchsuchen: "

 "Notes that match \"%s\""
 "Notizen, die zu „%s“ passen"

 "No notes match."
 "Keine Notiz passt."

 "No notes are set: add :brain (:paths (\"~/Notes\")) to config.eld"
 "Keine Notizen eingestellt: füge :brain (:paths (\"~/Notes\")) in config.eld ein"

 "Search my notes..."
 "Meine Notizen durchsuchen..."

 "Search your own notes (Obsidian or another folder), read only"
 "Deine eigenen Notizen durchsuchen (Obsidian oder ein anderer Ordner), nur lesend"
 "Local model: the reply ran past %d tokens and was cut off"
 "Lokales Modell: die Antwort ging über %d Tokens hinaus und wurde abgeschnitten"
 "Remix"
 "Remix"
 "Remix: %s fixes a copy of the work of %s at the same time (%s)"
 "Remix: %s korrigiert gleichzeitig eine Kopie der Arbeit von %s (%s)"
 "%s stopped (%s)"
 "%s hat angehalten (%s)"
 "%s changed nothing"
 "%s hat nichts geändert"
 "The fix of %s changed nothing"
 "Die Korrektur von %s hat nichts geändert"
 "The check of %s: %s (%s)"
 "Die Prüfung von %s: %s (%s)"
 "only it passed the check"
 "nur diese hat die Prüfung bestanden"
 "Neither attempt can go on"
 "Kein Versuch kann weitergehen"
 "Keeping the work of %s (%s): %s"
 "Die Arbeit von %s wird behalten (%s): %s"
 "Both attempts passed, and no agent can compare them now"
 "Beide Versuche haben bestanden, und kein Agent kann sie jetzt vergleichen"
 "Pick"
 "Auswahl"
 "Both attempts passed the check; comparing them: %s"
 "Beide Versuche haben die Prüfung bestanden; Vergleich: %s"
 "%s picked it"
 "%s hat sie gewählt"
 "The comparison %s gave no answer"
 "Der Vergleich %s hat keine Antwort gegeben"
 "comparing two attempts"
 "zwei Versuche werden verglichen"
 "The work keeps falling behind %s"
 "Die Arbeit fällt immer wieder hinter %s zurück"
 "Brought %s into the work, which had fallen behind"
 "%s wurde in die zurückgefallene Arbeit übernommen"
 "The work conflicts with %s, which moved on; %s resolves it (%s)"
 "Die Arbeit steht im Konflikt mit %s, das weiter ist; %s löst ihn (%s)"
 "it passed this work before"
 "hat diese Arbeit schon geprüft und bestätigt"
 "The judge said do not merge (%s)"
 "Entscheidung: nicht zusammenführen (%s)"
 "The tests failed after %s resolved the conflicts"
 "Die Tests schlugen fehl, nachdem %s die Konflikte gelöst hatte"
 "Running the tests on the work of %s"
 "Die Tests laufen auf der Arbeit von %s"
 "%s could not resolve the conflicts"
 "%s konnte die Konflikte nicht lösen"
 "%s resolved the conflicts in %s"
 "%s hat die Konflikte in %s gelöst"
 "The work conflicts with %s, which moved on; %s, on this computer, resolves it (%s)"
 "Die Arbeit steht im Konflikt mit %s, das weiter ist; %s auf diesem Computer löst ihn (%s)"
 "Resolve"
 "Lösen"
 "it passed the check first"
 "sie hat die Prüfung zuerst bestanden"
 "The tests of %s failed; fixing, round %d"
 "Die Tests von %s schlugen fehl; Korrektur, Runde %d"
 "Problems in the work of %s, recorded as %s; fixing, round %d"
 "Probleme in der Arbeit von %s, erfasst als %s; Korrektur, Runde %d"
 "%s used up its %d rounds of fixes"
 "%s hat seine %d Korrekturrunden aufgebraucht"
 "%s; fixing, round %d"
 "%s; Korrektur, Runde %d"
 "The work has no check that passed"
 "Die Arbeit hat keine bestandene Prüfung"
 "The check passed; waiting for the judge"
 "Die Prüfung ist bestanden; warte auf die Entscheidung"
 "The judge said do not merge; waiting for the check"
 "Entscheidung: nicht zusammenführen; warte auf die Prüfung"
 "The tests failed"
 "Die Tests schlugen fehl"
 "The tests failed (%s)"
 "Die Tests schlugen fehl (%s)"
 "The tests passed (%s)"
 "Die Tests sind bestanden (%s)"
 "%s did not pass, and the other attempt did"
 "%s hat die Prüfung nicht bestanden, der andere Versuch schon"
 "The agent did not start in time; starting it again"
 "Der Agent ist nicht rechtzeitig gestartet; er wird neu gestartet"
 "kiAI journal, %s"
 "kiAI-Journal, %s"
 "kiAI writes here what happened in this project: one comment each time `kiai` runs, and when a batch of `kiai auto` has ended. Leave it open."
 "kiAI schreibt hier, was in diesem Projekt geschah: ein Kommentar bei jedem Aufruf von `kiai` und wenn ein Stapel von `kiai auto` beendet ist. Bitte offen lassen."
 "Journal: written, not recorded (a dry run)"
 "Journal: geschrieben, nicht festgehalten (Probelauf)"
 "Journal: could not record it: %s"
 "Journal: konnte nicht festgehalten werden: %s"
 "Journal: recorded in %s"
 "Journal: festgehalten in %s"
 "_Written by %s on this computer from the facts below, which kiAI gathered._"
 "_Geschrieben von %s auf diesem Computer aus den Fakten unten, die kiAI gesammelt hat._"
 "Journal"
 "Journal"
 "Nothing happened since %s."
 "Seit %s ist nichts geschehen."
 "(on this computer: no cloud tokens)"
 "(auf diesem Computer: keine Cloud-Tokens)"
 "Tokens"
 "Tokens"
 "%d for `kiai auto` to take on; %d of them smaller points from checks."
 "%d für `kiai auto`; davon %d kleinere Punkte aus Prüfungen."
 "Open issues (%d)"
 "Offene Issues (%d)"
 "Commits (%d)"
 "Commits (%d)"
 "Stopped by a person (%d)"
 "Von einer Person gestoppt (%d)"
 "Under way (%d)"
 "In Arbeit (%d)"
 "Waiting for a person (%d)"
 "Warten auf eine Person (%d)"
 "Merged (%d)"
 "Gemergt (%d)"
 "From %s to %s."
 "Von %s bis %s."
 "Until %s."
 "Bis %s."
 "%d rounds of fixes, %.0f min"
 "%d Runden Korrekturen, %.0f min"
 "Merged into %s by the kiAI autopilot (run %s)."
 "Von kiAIs Autopilot in %s gemergt (Lauf %s)."
 "Smaller points, for later: %s"
 "Kleinere Punkte, für später: %s"
 "Could not record the smaller points: %s"
 "Die kleineren Punkte konnten nicht festgehalten werden: %s"
 "Listed by kiAI task %s (%s), whose check passed the work of %s: they did not hold up its merge."
 "Aufgeführt von kiAI-Aufgabe %s (%s), deren Prüfung die Arbeit von %s bestanden hat: Sie haben den Merge nicht aufgehalten."
 "Follow-ups from %s"
 "Offene Punkte aus %s"
 "Waiting for its turn: %s"
 "Wartet, bis es an der Reihe ist: %s"
 "Kept the lines that this work and %s both added (%s)"
 "Diese Arbeit und %s haben nur Zeilen hinzugefügt: die beider wurden behalten (%s)"
 "%s hit its usage limit and rests until %s; checking again"
 "%s hat sein Nutzungslimit erreicht und pausiert bis %s; erneute Prüfung"
 "The check %s did not finish (%s); checking again"
 "Die Prüfung %s wurde nicht beendet (%s); erneute Prüfung"
 "%s hit its usage limit and rests until %s; judging again"
 "%s hat sein Nutzungslimit erreicht und pausiert bis %s; erneutes Urteil"
 "The judge %s did not finish (%s); judging again"
 "Das Urteil %s wurde nicht beendet (%s); erneutes Urteil"
 "The agent shell of %s.  One line, one action: help lists the lines."
 "Die Agenten-Shell von %s.  Eine Zeile, eine Aktion: help zeigt die Zeilen."
 "Agent shell"
 "Agenten-Shell"
 "One short line per action: a task for an agent, an issue for the autopilot, a search"
 "Eine kurze Zeile pro Aktion: eine Aufgabe für einen Agenten, ein Issue für den Autopiloten, eine Suche"

 "Lesson"
 "Lehre"

 "Lessons for kiAI's agents on every project: one a line, as - lesson"
 "Lehren für kiAIs Agenten in jedem Projekt: eine pro Zeile, als - Lehre"

 "kiAI lessons, %s"
 "kiAI-Lehren, %s"

 "Learned a lesson from what was sent back: %s"
 "Lehre aus dem Zurückgegebenen gelernt: %s"

 "Lesson: "
 "Lehre: "

 "Lesson for all your projects: "
 "Lehre für alle deine Projekte: "
 "No plan B: the last %d in this project were not kept (`kiai stats')"
 "Kein Plan B: Die letzten %d in diesem Projekt wurden nicht übernommen (`kiai stats')"
 "%s changed nothing in the copy of the work"
 "%s hat an der Kopie der Arbeit nichts geändert"
 "(this computer)"
 "(dieser Computer)"
 "kiAI command (C-g to leave): "
 "kiAI-Befehl (C-g zum Verlassen): "
 "No kiAI command on %s"
 "Kein kiAI-Befehl auf %s"
 "This task"
 "Diese Aufgabe"
 "Open"
 "Öffnen"
 "Peek"
 "Vorschau"
 "Send more"
 "Nachsenden"
 "Diff"
 "Unterschiede"
 "Start or resume"
 "Starten oder fortsetzen"
 "Stop"
 "Anhalten"
 "Adopt into this branch"
 "In diesen Zweig übernehmen"
 "Delete"
 "Löschen"
 "Look"
 "Ansehen"
 "Refresh"
 "Aktualisieren"
 "Ask"
 "Fragen"
 "Explain this"
 "Das erklären"
 "Find bugs here"
 "Hier Fehler suchen"
 "Write tests for this"
 "Tests dafür schreiben")

(provide 'kiai-i18n-de)
;;; kiai-i18n-de.el ends here
