;;; kiai-i18n-es.el --- Spanish messages for kiAI Emacs  -*- lexical-binding: t; -*-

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
;; Spanish.  A missing pair shows the English.  `%s' and the other
;; format specs must stay in the same order.

;;; Code:

(require 'kiai-i18n)

(kiai-i18n-define es
 "kiAI: disconnected from %s (%s)"
 "kiAI: desconectado de %s (%s)"

 "kiAI: %s asks: %s  (%s to answer)"
 "kiAI: %s pregunta: %s  (%s para responder)"

 "%s is waiting for you"
 "%s te está esperando"

 "Waits for you"
 "Te espera"

 "Working"
 "En curso"

 "Queued"
 "En cola"

 "Done, not seen"
 "Terminada, sin ver"

 "Failed, not seen"
 "Fallida, sin ver"

 "Seen"
 "Vista"

 "%s finished"
 "%s ha terminado"

 "%s failed"
 "%s ha fallado"

 "Draft"
 "Borrador"

 "Needs you"
 "Requiere atención"

 "Done"
 "Terminada"

 "Failed"
 "Fallida"

 "Stopped"
 "Detenida"

 "Testing"
 "En pruebas"

 "General"
 "General"

 "Design"
 "Diseño"

 "Implement"
 "Implementación"

 "Research"
 "Investigación"

 "Review"
 "Revisión"

 "Lead"
 "Coordinación"

 " \\[kiai-dispatch] every command  \\[kiai-visit] open  \\[kiai-toggle-peek] peek  \\[kiai-new-task] task  \\[kiai-autopilot] autopilot  \\[kiai-answer] answer  \\[kiai-send] send more"
 " \\[kiai-dispatch] todas las órdenes  \\[kiai-visit] abrir  \\[kiai-toggle-peek] ojear  \\[kiai-new-task] tarea  \\[kiai-autopilot] piloto automático  \\[kiai-answer] responder  \\[kiai-send] enviar más"

 "Memory"
 "Memoria"

 "Compare"
 "Comparación"

 "   (\\[kiai-memory] list  \\[kiai-memory-search] search)"
 "   (\\[kiai-memory] lista  \\[kiai-memory-search] buscar)"

 "Needs you (%d)"
 "Requiere atención (%d)"

 "No tasks yet.\n\n  \\[kiai-plan]  plan: turn a goal into design → implement → review tasks, run in order\n  \\[kiai-new-task]  task: give one job to one agent\n  \\[kiai-compare]  compare: give the same request to several agents, side by side\n"
 "Aún no hay tareas.\n\n  \\[kiai-plan]  plan: convierte un objetivo en tareas de diseño → implementación → revisión, ejecutadas en orden\n  \\[kiai-new-task]  tarea: encarga un trabajo a un agente\n  \\[kiai-compare]  comparar: da la misma petición a varios agentes y muestra los resultados lado a lado\n"

 "Tasks"
 "Tareas"

 "Compare %s  %s  %s%s"
 "Comparación %s  %s  %s%s"

 "Plan %s  %s"
 "Plan %s  %s"

 "From %s"
 "De %s"

 " \\[kiai-send] send more  \\[kiai-diff] diff  \\[kiai-cancel] stop  \\[kiai-start] restart  \\[kiai-adopt] adopt  \\[kiai-answer] answer  \\[kiai-toggle-entry] fold  \\[kiai] board"
 " \\[kiai-send] enviar más  \\[kiai-diff] diferencias  \\[kiai-cancel] detener  \\[kiai-start] reiniciar  \\[kiai-adopt] incorporar  \\[kiai-answer] responder  \\[kiai-toggle-entry] plegar  \\[kiai] tablero"

 "This task was deleted."
 "Esta tarea se ha eliminado."

 "   \\[kiai-answer] to answer"
 "   \\[kiai-answer] para responder"

 "%s is working…"
 "%s está trabajando…"

 "Starts when the tasks it waits for are done."
 "Empieza cuando terminan las tareas de las que depende."

 "A draft: \\[kiai-start] starts it."
 "Es un borrador: \\[kiai-start] la inicia."

 "Request"
 "Petición"

 "You"
 "Tú"

 "Thinking"
 "Razonamiento"

 "Plan"
 "Plan"

 "More for %s"
 "Más para %s"

 " \\[kiai-compose-send] send   \\[kiai-compose-abort] cancel   \\[completion-at-point] complete a field"
 " \\[kiai-compose-send] enviar   \\[kiai-compose-abort] cancelar   \\[completion-at-point] completar un campo"

 "kiAI: sent to %s"
 "kiAI: enviado a %s"

 "kiAI: gave %s to %s"
 "kiAI: %s asignada a %s"

 "kiAI: plan %s"
 "kiAI: plan %s"

 "kiAI: comparing %s"
 "kiAI: comparando %s"

 "kiAI: recorded %s"
 "kiAI: se registró %s"

 "kiAI: %s (what you wrote is kept)"
 "kiAI: %s (lo que escribiste se conserva)"

 "New task"
 "Nueva tarea"

 "An empty Agent means the role's agent.  \\[completion-at-point] completes, \\[kiai-compose-send] creates the task"
 "Si Agent está vacío, se usa el agente del rol.  \\[completion-at-point] completa, \\[kiai-compose-send] crea la tarea"

 "Question"
 "Pregunta"

 "Design %s → implement %s → review %s   (Template: research starts with research, lead lets a lead agent split the work)"
 "Diseño %s → implementación %s → revisión %s   (Template: research empieza investigando, lead deja que un agente coordinador reparta el trabajo)"

 "(none: set :test in .kiai/config.eld)"
 "(ninguna: define :test en .kiai/config.eld)"

 "(no report yet)"
 "(aún no hay informe)"

 "Decision"
 "Decisión"

 "Issue"
 "Problema"

 "Experiment"
 "Experimento"

 "Research note"
 "Nota de investigación"

 "Note"
 "Nota"

 "Kind"
 "Tipo"

 "State"
 "Estado"

 "Title"
 "Título"

 "By"
 "Autor"

 "Date"
 "Fecha"

 " [search: %s]"
 " [búsqueda: %s]"

 "kiAI: %s has %d extensions; the board (C-c k k) asks whether to load them"
 "kiAI: %s tiene %d extensiones; el tablero (C-c k k) pregunta si cargarlas"

 " %s proposes the extension %s.  Read it (edit it if you like), then \\[kiai-extension-accept] loads it, \\[kiai-extension-reject] declines it"
 " %s propone la extensión %s.  Léela (puedes editarla); después, \\[kiai-extension-accept] la carga y \\[kiai-extension-reject] la rechaza"

 "kiAI: ● waits for you  ◐ working  ◉ done, not seen\nmouse-1: what needs you next"
 "kiAI: ● te espera  ◐ en curso  ◉ terminada, sin ver\nmouse-1: lo siguiente que requiere atención"

 "kiAI: nothing is waiting for you%s"
 "kiAI: no hay nada esperándote%s"

 " (%d working)"
 " (%d en curso)"

 "kiAI: %s %s failed%s"
 "kiAI: %s %s ha fallado%s"

 "kiAI: %s %s finished%s"
 "kiAI: %s %s ha terminado%s"

 "  %d more (j for the next)"
 "  %d más (j para la siguiente)"

 "kiAI: no tasks (not connected to any project)"
 "kiAI: no hay tareas (no hay ningún proyecto conectado)"

 " No project is\n connected.\n\n"
 " No hay ningún\n proyecto conectado.\n\n"

 " Opening a file of a project\n with .kiai connects to it.\n \\[kiai] opens the board\n"
 " Al abrir un archivo de un\n proyecto con .kiai, se conecta.\n \\[kiai] abre el tablero\n"

 "%d more (k for the board)"
 "%d más (k para el tablero)"

 "Other projects"
 "Otros proyectos"

 "RET connects"
 "RET conecta"

 "kiAI: connecting to %s…"
 "kiAI: conectando con %s…"

 "Quick question"
 "Pregunta rápida"

 "Run `npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp`"
 "Ejecuta `npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp`"

 "Log in to the Codex CLI (bundled with ChatGPT.app, or `npm i -g @openai/codex`)"
 "Inicia sesión en Codex CLI (incluido con ChatGPT.app, o `npm i -g @openai/codex`)"

 "Run `gemini` once in a terminal to log in"
 "Ejecuta `gemini` una vez en un terminal para iniciar sesión"

 "Write a plist such as (:test \"make check\" ...)"
 "Escribe un plist como (:test \"make check\" ...)"

 "%s is not read: write the settings in config.eld (an Emacs Lisp plist) in the same folder"
 "%s no se lee: escribe la configuración en config.eld (un plist de Emacs Lisp) en la misma carpeta"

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
 ";;; sample.el --- Ejemplo de extensión de proyecto de kiAI  -*- lexical-binding: t; -*-

;; Los archivos .el de esta carpeta (.kiai/ext/) se cargan cuando Emacs
;; abre este proyecto (la primera vez, se te pregunta).  Son Emacs Lisp
;; normal.  Los agentes también pueden proponer extensiones con la
;; herramienta MCP extension_write: la propuesta se muestra en Emacs y no
;; hace nada hasta que la cargues con C-c C-c.
;;
;; Hooks (cada función recibe un argumento, el plist del evento):
;;   kiai-task-created-functions  kiai-task-done-functions  kiai-task-failed-functions
;;   kiai-memory-added-functions  kiai-compare-done-functions  kiai-permission-functions

;; Registra cada tarea fallida como un problema en la memoria del proyecto.
(add-hook 'kiai-task-failed-functions
          (lambda (event)
            (let ((task (plist-get event :task)))
              (kiai-memory-add \"issue\"
                                (concat \"Tarea fallida: \" (plist-get task :title))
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
 ";; Configuración de kiAI para este proyecto; se combina sobre ~/.kiai/config.eld.
;; Es un plist de Emacs Lisp: quita el ;; delante de lo que vayas a usar.
(
 ;; :test \"make check\"     ; las pruebas del proyecto: las ejecutan comparaciones, comprobaciones, revisiones y kiai auto
 ;; :max-parallel 4
 ;; :language en            ; en ja zh ko es fr de
 ;; :verify \"auto\"          ; quién revisa el trabajo terminado: auto (el modelo de este ordenador), un agente u off
 ;; :auto (:merge \"ai\" :rounds 3 :remix \"auto\")  ; kiai auto: quién decide fusionar (ai o human), rondas de correcciones, quién remezcla el trabajo que sigue fallando (un agente, auto u off)
 ;; :review (:watch nil :every 10)  ; t: revisar las pull requests nuevas de GitHub cada 10 minutos
 ;; :brain (:paths (\"~/Notes\") :agents (\"local\"))  ; tus notas, solo lectura, para estos agentes
 ;;   con :grow \"~/Notes/kiAI\" en :brain, kiAI añade lo que aprendió a esa carpeta, y solo ahí
 ;; :lessons (:learn t :give 3 :writer \"local\")  ; lecciones de lo que las comprobaciones devolvieron: aprenderlas, cuántas recibe quien implementa, quién las redacta (off: las palabras de la comprobación)
 ;; :roles (:architect \"claude\" :implementer \"codex\" :researcher \"gemini\" :reviewer \"claude\")
 ;; :agents (:claude (:permissions \"ask\"      ; ask: decides tú / allow: siempre
 ;;                   :mode \"acceptEdits\"))   ; modo de sesión de ACP
 )
"

 "# Project memory\n\nDecisions, open issues, experiments, research and notes left by kiAI and its agents.\nOne Markdown file each, so they are committed and versioned with the code.\n"
 "# Memoria del proyecto\n\nDecisiones, problemas abiertos, experimentos, investigaciones y notas que dejan kiAI y sus agentes.\nUn archivo Markdown por entrada, para que se incluyan en los commits y tengan historial junto con el código.\n"

 "Stopped because kiAI restarted.  Send more to go on."
 "Detenida porque kiAI se reinició.  Envía más para continuar."

 "Could not prepare the task: %s"
 "No se pudo preparar la tarea: %s"

 "The changes of %s conflicted and were not merged: %s"
 "Los cambios de %s entraron en conflicto y no se fusionaron: %s"

 "Could not start the agent: %s"
 "No se pudo iniciar el agente: %s"

 "The agent stopped (%s)"
 "El agente se detuvo (%s)"

 "Other tasks wait for this task"
 "Otras tareas esperan a esta tarea"

 "The agent's process ended.  %s"
 "El proceso del agente terminó.  %s"

 "Permission"
 "Permiso"

 "Allowed automatically: %s"
 "Permitido automáticamente: %s"

 "Comparing needs at least two agents"
 "Para comparar se necesitan al menos dos agentes"

 "Compare %s: %s"
 "Comparación %s: %s"

 "Compare: %s"
 "Comparación: %s"

 "This task has no branch yet"
 "Esta tarea aún no tiene rama"

 "A task that is still working cannot be adopted"
 "No se puede incorporar una tarea que sigue en curso"

 "Adopted into %s (%s)"
 "Incorporada en %s (%s)"

 "Adopted “%s” into %s"
 "Se incorporó «%s» en %s"

 "Extension %s was loaded"
 "Se cargó la extensión %s"

 "Extension %s was not loaded"
 "No se cargó la extensión %s"

 "kiAI %s: checking the setup"
 "kiAI %s: comprobación de la configuración"

 " (29.1 or later is needed)"
 " (se necesita 29.1 o posterior)"

 "Startup"
 "Arranque"

 "%s s"
 "%s s"

 "kiAI's Lisp"
 "Lisp de kiAI"

 "Kernel and agents"
 "Kernel y agentes"

 "not found"
 "no encontrado"

 "Kernel"
 "Kernel"

 "%s runs kiai-kernel.el"
 "%s ejecuta kiai-kernel.el"

 "ready"
 "listo"

 "This project"
 "Este proyecto"

 "%s (its kernel is running)"
 "%s (su kernel está en marcha)"

 "%s (its kernel is not running yet)"
 "%s (su kernel aún no se ha iniciado)"

 "Settings"
 "Configuración"

 "Other"
 "Otros"

 "Errors at startup"
 "Errores al arrancar"

 "none"
 "ninguno"

 "What needs you next"
 "Siguiente pendiente"

 "Questions waiting for you, then finished tasks you have not seen"
 "Preguntas que te esperan y, después, tareas terminadas que no has visto"

 "Sidebar"
 "Barra lateral"

 "The agents of every connected project"
 "Los agentes de todos los proyectos conectados"

 "Ask about where you are, in a window from the top"
 "Preguntar sobre donde estás, en una ventana que se abre arriba"

 "Go to a task..."
 "Ir a una tarea..."

 "Board"
 "Tablero"

 "The tasks and questions of this project"
 "Las tareas y preguntas de este proyecto"

 "New task..."
 "Nueva tarea..."

 "Ask about the selection..."
 "Preguntar sobre la selección..."

 "Plan..."
 "Planificar..."

 "Compare agents..."
 "Comparar agentes..."

 "Answer a question"
 "Responder a una pregunta"

 "Search memory..."
 "Buscar en la memoria..."

 "Record in memory..."
 "Registrar en la memoria..."

 "Extensions folder"
 "Carpeta de extensiones"

 "Check the setup"
 "Comprobar la configuración"

 "Open my settings"
 "Abrir mi configuración"

 "kiAI: bad message from kernel: %S"
 "kiAI: mensaje no válido del kernel: %S"

 "kiAI: %s timed out"
 "kiAI: se agotó el tiempo de espera de %s"

 "kiAI needs a git repository"
 "kiAI necesita un repositorio git"

 "kiAI: the kernel did not start; see %s"
 "kiAI: el kernel no se inició; consulta %s"

 "kiAI project: "
 "Proyecto de kiAI: "

 "unavailable"
 "no disponible"

 "needs setup"
 "requiere configuración"

 "%d working"
 "%d en curso"

 "No task here"
 "Aquí no hay ninguna tarea"

 "No task %s"
 "No existe la tarea %s"

 "No tasks"
 "No hay tareas"

 "kiAI: started %s"
 "kiAI: %s iniciada"

 "kiAI: stopped %s"
 "kiAI: %s detenida"

 "kiAI: deleted %s"
 "kiAI: %s eliminada"

 "kiAI: adopted %s as %s"
 "kiAI: %s incorporada como %s"

 "kiAI: no changes yet"
 "kiAI: aún no hay cambios"

 "Task %s has no worktree yet"
 "La tarea %s aún no tiene worktree"

 "Copied %s"
 "Copiado: %s"

 "No permission requests"
 "No hay solicitudes de permiso"

 "Answer: "
 "Respuesta: "

 "The separator line is missing"
 "Falta la línea separadora"

 "Nothing to send"
 "No hay nada que enviar"

 "Write the goal below the separator"
 "Escribe el objetivo debajo del separador"

 "Discard this text? "
 "¿Descartar este texto? "

 "Comparison: "
 "Comparación: "

 "Prompt"
 "Instrucción"

 "No file for %s"
 "No hay archivo para %s"

 "No record here"
 "Aquí no hay ningún registro"

 "Search memory: "
 "Buscar en la memoria: "

 "Kind (empty for all): "
 "Tipo (vacío para todos): "

 "Record: "
 "Registro: "

 "Kind: "
 "Tipo: "

 "kiAI: %s proposed extension %s — review it in %s"
 "kiAI: %s propuso la extensión %s; revísala en %s"

 "kiAI: loaded %s"
 "kiAI: se cargó %s"

 "kiAI: removed %s"
 "kiAI: se eliminó %s"

 "Task: "
 "Tarea: "

 "Nothing here"
 "Aquí no hay nada"

 "Not a connected project"
 "No es un proyecto conectado"

 "%s is not waiting for you"
 "%s no te está esperando"

 "Write the request below the separator"
 "Escribe la petición debajo del separador"

 "Not a task"
 "No es una tarea"

 "Put a .gguf model in ~/.kiai/models, or set :local (:model \"...\") in config.eld"
 "Pon un modelo .gguf en ~/.kiai/models, o define :local (:model \"...\") en config.eld"

 "The model %s does not exist"
 "El modelo %s no existe"

 "Install llama.cpp (%s) for llama-server"
 "Instala llama.cpp (%s) para tener llama-server"

 "llama-server did not start in %d minutes%s; see %s"
 "llama-server no arrancó en %d minutos%s; mira %s"

 " (the computer is busy: a load of %.0f on %d cores)"
 " (el ordenador está ocupado: carga de %.0f en %d núcleos)"

 "llama-server stopped while it was starting. The end of %s:\n\n%s"
 "llama-server se detuvo mientras arrancaba. El final de %s:\n\n%s"

 "The local model could not run (%s), so kiAI ran only the project's tests; no one read the code."
 "El modelo local no pudo ejecutarse (%s), así que kiAI solo ejecutó las pruebas del proyecto; nadie leyó el código."

 "Local model: %d steps, read %d new tokens at %.0f/s (%d more from the cache), wrote %d at %.1f/s, %.0f s"
 "Modelo local: %d pasos, leyó %d tokens nuevos a %.0f/s (%d más de la caché), escribió %d a %.1f/s, %.0f s"

 "Local model: %s"
 "Modelo local: %s"

 "kiAI: stopped the local model"
 "kiAI: se detuvo el modelo local"

 "kiAI: the local model is not running"
 "kiAI: el modelo local no está en marcha"

 "Verify"
 "Verificar"

 "%s found problems in %s: see %s"
 "%s encontró problemas en %s: ver %s"

 "passed"
 "correcto"

 "found problems"
 "con problemas"

 "checking"
 "revisando"

 "no verdict"
 "sin veredicto"

 "named in :roles"
 "indicado en :roles"

 "named in :verify"
 "nombrado en :verify"

 "runs on this computer"
 "se ejecuta en este ordenador"

 "the least busy that can run"
 "el menos ocupado de los que pueden ejecutarse"

 "%s is busy"
 "%s está ocupado"

 "%s cannot run now"
 "%s no puede ejecutarse ahora"

 "in a session of its own"
 "en su propia sesión"

 "%d tasks at work"
 "%d tareas en curso"

 "Started: %s"
 "Iniciado: %s"

 "Stopped by a person"
 "Detenido manualmente"

 "Autopilot"
 "Piloto automático"

 "Stopped: %s"
 "Detenido: %s"

 "Opened by the kiAI autopilot (run %s)."
 "Abierto por el piloto automático de kiAI (ejecución %s)."

 "Opened issue %s"
 "Issue %s abierto"

 "chosen by a person"
 "elegido manualmente"

 "No agent can work now"
 "Ahora no hay ningún agente que pueda trabajar"

 "Implementing: %s"
 "Implementando: %s"

 "The implementer stopped (%s)"
 "El agente de implementación se detuvo (%s)"

 "The implementer changed nothing"
 "El agente de implementación no cambió nada"

 "The fix changed nothing"
 "La corrección no cambió nada"

 "No agent can check the work now"
 "Ahora no hay ningún agente que pueda verificar el trabajo"

 "Checking: %s"
 "Verificando: %s"

 "The check passed (%s)"
 "Verificación superada (%s)"

 "The check found problems"
 "La verificación encontró problemas"

 "The check %s gave no verdict"
 "La verificación %s no dio veredicto"

 "The check %s did not finish (%s)"
 "La verificación %s no terminó (%s)"

 "%s, and %d rounds of fixes are used up"
 "%s, y se agotaron las %d rondas de corrección"

 "Problems in %s, round %d"
 "Problemas en %s, ronda %d"

 "Found by kiAI task %s (%s) for %s."
 "Encontrado por la tarea de kiAI %s (%s) para %s."

 "%s, recorded as %s; fixing, round %d"
 "%s, registrado como %s; corrigiendo, ronda %d"

 "The work does not merge cleanly into %s: %s"
 "El trabajo no se fusiona limpiamente en %s: %s"

 "The work has no changes against %s"
 "El trabajo no tiene cambios respecto a %s"

 "Committed %s on %s"
 "Commit %s creado en %s"

 "Pushed the fixes to %s"
 "Correcciones enviadas a %s"

 "Opened pull request %s"
 "Pull request %s abierta"

 "Summary"
 "Resumen"

 "Background"
 "Contexto"

 "Issue %s, taken on by the kiAI autopilot (run %s): %s implemented it and %s checked it."
 "Issue %s, asumido por el piloto automático de kiAI (ejecución %s): %s lo implementó y %s lo verificó."

 "Changes"
 "Cambios"

 "How to test"
 "Cómo probar"

 "No test command is set (:test)."
 "No hay comando de pruebas configurado (:test)."

 "Related issues"
 "Issues relacionados"

 "Ready for you to merge: %s"
 "Listo para que fusiones: %s"

 "No agent can judge the work now"
 "Ahora no hay ningún agente que pueda juzgar el trabajo"

 "Judge"
 "Juez"

 "Judging: %s"
 "Juzgando: %s"

 "The judge said merge (%s)"
 "El juez dijo que se fusione (%s)"

 "The judge said do not merge"
 "El juez dijo que no se fusione"

 "The judge %s gave no decision"
 "El juez %s no dio una decisión"

 "Ready to merge %s into %s, but your checkout is not on it or has changes"
 "Se puede fusionar %s en %s, pero tu copia de trabajo no está en esa rama o tiene cambios"

 "Merged into %s%s"
 "Fusionado en %s%s"

 "Autopilot %s  %s"
 "Piloto automático %s  %s"

 "opening the issue"
 "abriendo el issue"

 "working"
 "trabajando"

 "fixing, round %d"
 "corrigiendo, ronda %d"

 "judging"
 "juzgando"

 "merging"
 "fusionando"

 "Goal for the autopilot: "
 "Objetivo para el piloto automático: "

 "Agent: "
 "Agente: "

 "kiAI: autopilot %s started: %s"
 "kiAI: piloto automático %s iniciado: %s"

 "Autopilot..."
 "Piloto automático..."

 "Take a goal to a merged pull request: issue, work, checks, review, merge"
 "Lleva un objetivo hasta una pull request fusionada: issue, trabajo, verificaciones, revisión, fusión"

 "Posted a review on #%d: %s"
 "Revisión publicada en #%d: %s"

 "Could not post the review: %s"
 "No se pudo publicar la revisión: %s"

 "The review %s did not finish (%s)"
 "La revisión %s no terminó (%s)"

 "No agent can review now"
 "Ahora no hay ningún agente que pueda revisar"

 "The head of pull request #%d (%s) could not be fetched"
 "No se pudo obtener la cabeza de la pull request #%d (%s)"

 "Reviewing a pull request needs a GitHub origin and the GitHub CLI (gh)"
 "Revisar una pull request requiere un origin en GitHub y la CLI de GitHub (gh)"

 "Give the number of a pull request"
 "Indica el número de una pull request"

 "Review: changes suggested"
 "Revisión: se sugieren cambios"

 "Review: looks good"
 "Revisión: todo bien"


 "Judge: merge"
 "Juez: fusionar"

 "What each check and the judge found is posted below, as reviews."
 "Lo que encontró cada verificación y el juez se publica abajo, como revisiones."

 "Check: found problems"
 "Verificación: encontró problemas"

 "Check: passed"
 "Verificación: superada"

 "Posted on %s: %s"
 "Publicado en %s: %s"

 "By %s in kiAI (task %s)."
 "Por %s en kiAI (tarea %s)."

 "kiAI: %s is reviewing #%d; the review goes on the pull request"
 "kiAI: %s está revisando #%d; la revisión se publicará en la pull request"

 "Pull request number: "
 "Número de la pull request: "

 "Review PR"
 "Revisar PR"

 "Review Pull Request..."
 "Revisar pull request..."

 "Have an agent review a pull request and comment on it"
 "Pide a un agente que revise una pull request y la comente"

 "The review %s gave no verdict, so nothing was posted"
 "La revisión %s no dio veredicto, así que no se publicó nada"
 "No test command is set (`:test` in .kiai/config.eld), so kiAI ran no tests."
 "No hay un comando de pruebas configurado (`:test` en .kiai/config.eld), así que kiAI no ejecutó pruebas."
 "Tests run by kiAI (`%s`): passed in %.1f s."
 "Pruebas ejecutadas por kiAI (`%s`): pasaron en %.1f s."
 "Tests run by kiAI (`%s`): failed (exit %d) in %.1f s."
 "Pruebas ejecutadas por kiAI (`%s`): fallaron (salida %d) en %.1f s."

 "Problems in %s: %s"
 "Problemas en %s: %s"

 "The fix changed nothing; asking again, with the implementer's answer"
 "La corrección no cambió nada; se pregunta de nuevo, con la respuesta del agente de implementación"

 "Search your notes: "
 "Buscar en tus notas: "

 "Notes that match \"%s\""
 "Notas que coinciden con «%s»"

 "No notes match."
 "Ninguna nota coincide."

 "No notes are set: add :brain (:paths (\"~/Notes\")) to config.eld"
 "No hay notas configuradas: añade :brain (:paths (\"~/Notes\")) a config.eld"

 "Search my notes..."
 "Buscar en mis notas..."

 "Search your own notes (Obsidian or another folder), read only"
 "Buscar en tus propias notas (Obsidian u otra carpeta), solo lectura"
 "Local model: the reply ran past %d tokens and was cut off"
 "Modelo local: la respuesta pasó de %d tokens y se cortó"
 "Remix"
 "Remezcla"
 "Remix: %s fixes a copy of the work of %s at the same time (%s)"
 "Remezcla: %s corrige a la vez una copia del trabajo de %s (%s)"
 "%s stopped (%s)"
 "%s se detuvo (%s)"
 "%s changed nothing"
 "%s no cambió nada"
 "The fix of %s changed nothing"
 "La corrección de %s no cambió nada"
 "The check of %s: %s (%s)"
 "La comprobación de %s: %s (%s)"
 "only it passed the check"
 "solo este pasó la comprobación"
 "Neither attempt can go on"
 "Ningún intento puede continuar"
 "Keeping the work of %s (%s): %s"
 "Se conserva el trabajo de %s (%s): %s"
 "Both attempts passed, and no agent can compare them now"
 "Ambos intentos pasaron, y ningún agente puede compararlos ahora"
 "Pick"
 "Elegir"
 "Both attempts passed the check; comparing them: %s"
 "Ambos intentos pasaron la comprobación; comparándolos: %s"
 "%s picked it"
 "%s lo eligió"
 "The comparison %s gave no answer"
 "La comparación %s no dio respuesta"
 "comparing two attempts"
 "comparando dos intentos"
 "The work keeps falling behind %s"
 "El trabajo sigue quedándose atrás respecto a %s"
 "Brought %s into the work, which had fallen behind"
 "Se incorporó %s al trabajo, que se había quedado atrás"
 "The work conflicts with %s, which moved on; %s resolves it (%s)"
 "El trabajo choca con %s, que avanzó; %s lo resuelve (%s)"
 "it passed this work before"
 "ya aprobó este trabajo"
 "The judge said do not merge (%s)"
 "El juez dijo que no se fusione (%s)"
 "The tests failed after %s resolved the conflicts"
 "Las pruebas fallaron después de que %s resolviera los conflictos"
 "Running the tests on the work of %s"
 "Ejecutando las pruebas sobre el trabajo de %s"
 "%s could not resolve the conflicts"
 "%s no pudo resolver los conflictos"
 "%s resolved the conflicts in %s"
 "%s resolvió los conflictos en %s"
 "The work conflicts with %s, which moved on; %s, on this computer, resolves it (%s)"
 "El trabajo choca con %s, que avanzó; %s, en este ordenador, lo resuelve (%s)"
 "Resolve"
 "Resolver"
 "it passed the check first"
 "pasó la comprobación primero"
 "The tests of %s failed; fixing, round %d"
 "Las pruebas de %s fallaron; corrigiendo, ronda %d"
 "Problems in the work of %s, recorded as %s; fixing, round %d"
 "Problemas en el trabajo de %s, registrados como %s; corrigiendo, ronda %d"
 "%s used up its %d rounds of fixes"
 "%s agotó sus %d rondas de correcciones"
 "%s; fixing, round %d"
 "%s; corrigiendo, ronda %d"
 "The work has no check that passed"
 "El trabajo no tiene ninguna comprobación aprobada"
 "The check passed; waiting for the judge"
 "La comprobación pasó; esperando al juez"
 "The judge said do not merge; waiting for the check"
 "El juez dijo que no se fusione; esperando la comprobación"
 "The tests failed"
 "Las pruebas fallaron"
 "The tests failed (%s)"
 "Las pruebas fallaron (%s)"
 "The tests passed (%s)"
 "Las pruebas pasaron (%s)"
 "%s did not pass, and the other attempt did"
 "%s no pasó la comprobación, y el otro intento sí"
 "The agent did not start in time; starting it again"
 "El agente no arrancó a tiempo; se vuelve a iniciar"
 "kiAI journal, %s"
 "Diario de kiAI, %s"
 "kiAI writes here what happened in this project: one comment each time `kiai` runs, and when a batch of `kiai auto` has ended. Leave it open."
 "kiAI escribe aquí lo que ocurrió en este proyecto: un comentario cada vez que se ejecuta `kiai` y cuando termina un lote de `kiai auto`. Déjelo abierto."
 "Journal: written, not recorded (a dry run)"
 "Diario: escrito, no registrado (prueba)"
 "Journal: could not record it: %s"
 "Diario: no se pudo registrar: %s"
 "Journal: recorded in %s"
 "Diario: registrado en %s"
 "_Written by %s on this computer from the facts below, which kiAI gathered._"
 "_Escrito por %s en este ordenador a partir de los hechos de abajo, que reunió kiAI._"
 "Journal"
 "Diario"
 "Nothing happened since %s."
 "No ha ocurrido nada desde %s."
 "(on this computer: no cloud tokens)"
 "(en este ordenador: sin tokens de la nube)"
 "Tokens"
 "Tokens"
 "%d for `kiai auto` to take on; %d of them smaller points from checks."
 "%d para que `kiai auto` las aborde; %d de ellas son puntos menores de las verificaciones."
 "Open issues (%d)"
 "Issues abiertas (%d)"
 "Commits (%d)"
 "Commits (%d)"
 "Stopped by a person (%d)"
 "Detenidas por una persona (%d)"
 "Under way (%d)"
 "En curso (%d)"
 "Waiting for a person (%d)"
 "Esperando a una persona (%d)"
 "Merged (%d)"
 "Fusionadas (%d)"
 "From %s to %s."
 "Del %s al %s."
 "Until %s."
 "Hasta %s."
 "%d rounds of fixes, %.0f min"
 "%d rondas de correcciones, %.0f min"
 "Merged into %s by the kiAI autopilot (run %s)."
 "Fusionado en %s por el piloto automático de kiAI (ejecución %s)."
 "Smaller points, for later: %s"
 "Puntos menores, para más adelante: %s"
 "Could not record the smaller points: %s"
 "No se pudieron registrar los puntos menores: %s"
 "Listed by kiAI task %s (%s), whose check passed the work of %s: they did not hold up its merge."
 "Los enumeró la tarea %s de kiAI (%s), cuya verificación aprobó el trabajo de %s: no detuvieron su fusión."
 "Follow-ups from %s"
 "Puntos pendientes de %s"
 "Waiting for its turn: %s"
 "Esperando su turno: %s"
 "Kept the lines that this work and %s both added (%s)"
 "Este trabajo y %s solo añadieron líneas: se conservaron las de ambos (%s)"
 "%s hit its usage limit and rests until %s; checking again"
 "%s llegó a su límite de uso y descansa hasta las %s; se comprueba de nuevo"
 "The check %s did not finish (%s); checking again"
 "La comprobación %s no terminó (%s); se comprueba de nuevo"
 "%s hit its usage limit and rests until %s; judging again"
 "%s llegó a su límite de uso y descansa hasta las %s; se juzga de nuevo"
 "The judge %s did not finish (%s); judging again"
 "El juicio %s no terminó (%s); se juzga de nuevo"
 "The agent shell of %s.  One line, one action: help lists the lines."
 "El shell de agentes de %s.  Una línea, una acción: help muestra las líneas."
 "Agent shell"
 "Shell de agentes"
 "One short line per action: a task for an agent, an issue for the autopilot, a search"
 "Una línea corta por acción: una tarea para un agente, una issue para el piloto automático, una búsqueda"

 "Lesson"
 "Lección"

 "Lessons for kiAI's agents on every project: one a line, as - lesson"
 "Lecciones para los agentes de kiAI en todos los proyectos: una por línea, como - lección"

 "kiAI lessons, %s"
 "Lecciones de kiAI, %s"

 "Learned a lesson from what was sent back: %s"
 "Lección aprendida de lo que se devolvió: %s"

 "Lesson: "
 "Lección: "

 "Lesson for all your projects: "
 "Lección para todos tus proyectos: "
 "No plan B: the last %d in this project were not kept (`kiai stats')"
 "Sin plan B: los últimos %d de este proyecto no se conservaron (`kiai stats')"
 "%s changed nothing in the copy of the work"
 "%s no cambió nada en la copia del trabajo"
 "(this computer)"
 "(este ordenador)"
 "kiAI command (C-g to leave): "
 "Orden de kiAI (C-g para salir): "
 "No kiAI command on %s"
 "No hay orden de kiAI en %s"
 "This task"
 "Esta tarea"
 "Open"
 "Abrir"
 "Peek"
 "Ojear"
 "Send more"
 "Enviar más"
 "Diff"
 "Diferencias"
 "Start or resume"
 "Iniciar o reanudar"
 "Stop"
 "Detener"
 "Adopt into this branch"
 "Adoptar en esta rama"
 "Delete"
 "Eliminar"
 "Look"
 "Ver"
 "Refresh"
 "Actualizar"
 "Ask"
 "Preguntar"
 "Explain this"
 "Explicar esto"
 "Find bugs here"
 "Buscar errores aquí"
 "Write tests for this"
 "Escribir pruebas para esto")

(provide 'kiai-i18n-es)
;;; kiai-i18n-es.el ends here
