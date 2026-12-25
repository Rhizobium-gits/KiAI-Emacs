;;; kiai-i18n-fr.el --- French messages for kiAI Emacs  -*- lexical-binding: t; -*-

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
;; French.  A missing pair shows the English.  `%s' and the other
;; format specs must stay in the same order.

;;; Code:

(require 'kiai-i18n)

(kiai-i18n-define fr
 "kiAI: disconnected from %s (%s)"
 "kiAI: déconnecté de %s (%s)"

 "kiAI: %s asks: %s  (%s to answer)"
 "kiAI: %s demande : %s  (%s pour répondre)"

 "%s is waiting for you"
 "%s vous attend"

 "Waits for you"
 "Vous attend"

 "Working"
 "En cours"

 "Queued"
 "En file d'attente"

 "Done, not seen"
 "Terminée, non vue"

 "Failed, not seen"
 "Échouée, non vue"

 "Seen"
 "Vue"

 "%s finished"
 "%s a terminé"

 "%s failed"
 "%s a échoué"

 "Draft"
 "Brouillon"

 "Needs you"
 "Action requise"

 "Done"
 "Terminée"

 "Failed"
 "Échouée"

 "Stopped"
 "Arrêtée"

 "Testing"
 "Test en cours"

 "General"
 "Général"

 "Design"
 "Conception"

 "Implement"
 "Implémentation"

 "Research"
 "Recherche"

 "Review"
 "Relecture"

 "Lead"
 "Coordination"

 " \\[kiai-dispatch] every command  \\[kiai-visit] open  \\[kiai-toggle-peek] peek  \\[kiai-new-task] task  \\[kiai-autopilot] autopilot  \\[kiai-answer] answer  \\[kiai-send] send more"
 " \\[kiai-dispatch] toutes les commandes  \\[kiai-visit] ouvrir  \\[kiai-toggle-peek] aperçu  \\[kiai-new-task] tâche  \\[kiai-autopilot] pilote automatique  \\[kiai-answer] répondre  \\[kiai-send] envoyer la suite"

 "Memory"
 "Mémoire"

 "Compare"
 "Comparaison"

 "   (\\[kiai-memory] list  \\[kiai-memory-search] search)"
 "   (\\[kiai-memory] liste  \\[kiai-memory-search] rechercher)"

 "Needs you (%d)"
 "Action requise (%d)"

 "No tasks yet.\n\n  \\[kiai-plan]  plan: turn a goal into design → implement → review tasks, run in order\n  \\[kiai-new-task]  task: give one job to one agent\n  \\[kiai-compare]  compare: give the same request to several agents, side by side\n"
 "Aucune tâche pour l'instant.\n\n  \\[kiai-plan]  plan : découper un objectif en tâches conception → implémentation → relecture, exécutées dans l'ordre\n  \\[kiai-new-task]  tâche : confier un travail à un agent\n  \\[kiai-compare]  comparer : donner la même demande à plusieurs agents, côte à côte\n"

 "Tasks"
 "Tâches"

 "Compare %s  %s  %s%s"
 "Comparaison %s  %s  %s%s"

 "Plan %s  %s"
 "Plan %s  %s"

 "From %s"
 "De %s"

 " \\[kiai-send] send more  \\[kiai-diff] diff  \\[kiai-cancel] stop  \\[kiai-start] restart  \\[kiai-adopt] adopt  \\[kiai-answer] answer  \\[kiai-toggle-entry] fold  \\[kiai] board"
 " \\[kiai-send] envoyer la suite  \\[kiai-diff] différences  \\[kiai-cancel] arrêter  \\[kiai-start] relancer  \\[kiai-adopt] intégrer  \\[kiai-answer] répondre  \\[kiai-toggle-entry] replier  \\[kiai] tableau"

 "This task was deleted."
 "Cette tâche a été supprimée."

 "   \\[kiai-answer] to answer"
 "   \\[kiai-answer] pour répondre"

 "%s is working…"
 "%s travaille…"

 "Starts when the tasks it waits for are done."
 "Démarre quand les tâches dont elle dépend sont terminées."

 "A draft: \\[kiai-start] starts it."
 "Brouillon : \\[kiai-start] la démarre."

 "Request"
 "Demande"

 "You"
 "Vous"

 "Thinking"
 "Réflexion"

 "Plan"
 "Plan"

 "More for %s"
 "Suite pour %s"

 " \\[kiai-compose-send] send   \\[kiai-compose-abort] cancel   \\[completion-at-point] complete a field"
 " \\[kiai-compose-send] envoyer   \\[kiai-compose-abort] annuler   \\[completion-at-point] compléter un champ"

 "kiAI: sent to %s"
 "kiAI: envoyé à %s"

 "kiAI: gave %s to %s"
 "kiAI: %s confiée à %s"

 "kiAI: plan %s"
 "kiAI: plan %s"

 "kiAI: comparing %s"
 "kiAI: comparaison %s lancée"

 "kiAI: recorded %s"
 "kiAI: %s enregistré"

 "kiAI: %s (what you wrote is kept)"
 "kiAI: %s (votre texte est conservé)"

 "New task"
 "Nouvelle tâche"

 "An empty Agent means the role's agent.  \\[completion-at-point] completes, \\[kiai-compose-send] creates the task"
 "Si Agent est vide, l'agent du rôle est utilisé.  \\[completion-at-point] complète, \\[kiai-compose-send] crée la tâche"

 "Question"
 "Question"

 "Design %s → implement %s → review %s   (Template: research starts with research, lead lets a lead agent split the work)"
 "Conception %s → implémentation %s → relecture %s   (Template: research commence par la recherche, lead laisse un agent coordinateur répartir le travail)"

 "(none: set :test in .kiai/config.eld)"
 "(aucun : définissez :test dans .kiai/config.eld)"

 "(no report yet)"
 "(pas encore de rapport)"

 "Decision"
 "Décision"

 "Issue"
 "Problème"

 "Experiment"
 "Expérience"

 "Research note"
 "Note de recherche"

 "Note"
 "Note"

 "Kind"
 "Type"

 "State"
 "État"

 "Title"
 "Titre"

 "By"
 "Auteur"

 "Date"
 "Date"

 " [search: %s]"
 " [recherche : %s]"

 "kiAI: %s has %d extensions; the board (C-c k k) asks whether to load them"
 "kiAI: %s contient %d extensions ; le tableau (C-c k k) demande s'il faut les charger"

 " %s proposes the extension %s.  Read it (edit it if you like), then \\[kiai-extension-accept] loads it, \\[kiai-extension-reject] declines it"
 " %s propose l'extension %s.  Lisez-la (modifiez-la si vous le souhaitez), puis \\[kiai-extension-accept] la charge, \\[kiai-extension-reject] la refuse"

 "kiAI: ● waits for you  ◐ working  ◉ done, not seen\nmouse-1: what needs you next"
 "kiAI: ● vous attend  ◐ en cours  ◉ terminée, non vue\nmouse-1: élément suivant à traiter"

 "kiAI: nothing is waiting for you%s"
 "kiAI: rien ne vous attend%s"

 " (%d working)"
 " (%d en cours)"

 "kiAI: %s %s failed%s"
 "kiAI: %s %s a échoué%s"

 "kiAI: %s %s finished%s"
 "kiAI: %s %s a terminé%s"

 "  %d more (j for the next)"
 "  %d de plus (j pour la suivante)"

 "kiAI: no tasks (not connected to any project)"
 "kiAI: aucune tâche (connecté à aucun projet)"

 " No project is\n connected.\n\n"
 " Aucun projet\n connecté.\n\n"

 " Opening a file of a project\n with .kiai connects to it.\n \\[kiai] opens the board\n"
 " Ouvrir un fichier d'un projet\n avec .kiai vous y connecte.\n \\[kiai] ouvre le tableau\n"

 "%d more (k for the board)"
 "%d de plus (k pour le tableau)"

 "Other projects"
 "Autres projets"

 "RET connects"
 "RET pour se connecter"

 "kiAI: connecting to %s…"
 "kiAI: connexion à %s…"

 "Quick question"
 "Question rapide"

 "Run `npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp`"
 "Exécutez `npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp`"

 "Log in to the Codex CLI (bundled with ChatGPT.app, or `npm i -g @openai/codex`)"
 "Connectez-vous à Codex CLI (fourni avec ChatGPT.app, ou `npm i -g @openai/codex`)"

 "Run `gemini` once in a terminal to log in"
 "Lancez `gemini` une fois dans un terminal pour vous connecter"

 "Write a plist such as (:test \"make check\" ...)"
 "Écrivez une plist comme (:test \"make check\" ...)"

 "%s is not read: write the settings in config.eld (an Emacs Lisp plist) in the same folder"
 "%s n'est pas lu : écrivez les réglages dans config.eld (une plist Emacs Lisp) dans le même dossier"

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
 ";;; sample.el --- Exemple d'extension de projet kiAI  -*- lexical-binding: t; -*-

;; Les fichiers .el de ce dossier (.kiai/ext/) sont chargés quand Emacs
;; ouvre ce projet (la première fois, on vous le demande).  C'est de
;; l'Emacs Lisp ordinaire.  Les agents peuvent aussi proposer des
;; extensions avec l'outil MCP extension_write : une proposition s'affiche
;; dans Emacs et ne fait rien tant que vous ne la chargez pas avec C-c C-c.
;;
;; Hooks (chaque fonction reçoit un argument, la plist de l'événement) :
;;   kiai-task-created-functions  kiai-task-done-functions  kiai-task-failed-functions
;;   kiai-memory-added-functions  kiai-compare-done-functions  kiai-permission-functions

;; Enregistrer chaque tâche échouée comme problème dans la mémoire du projet.
(add-hook 'kiai-task-failed-functions
          (lambda (event)
            (let ((task (plist-get event :task)))
              (kiai-memory-add \"issue\"
                                (concat \"Tâche échouée : \" (plist-get task :title))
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
 ";; Réglages kiAI de ce projet, fusionnés par-dessus ~/.kiai/config.eld.
;; Une plist Emacs Lisp : retirez le ;; devant ce que vous utilisez.
(
 ;; :test \"make check\"     ; les tests du projet : lancés par les comparaisons, vérifications, revues et kiai auto
 ;; :max-parallel 4
 ;; :language en            ; en ja zh ko es fr de
 ;; :verify \"auto\"          ; qui vérifie le travail terminé : auto (le modèle de cet ordinateur), un agent, ou off
 ;; :auto (:merge \"ai\" :rounds 3 :remix \"auto\")  ; kiai auto : qui décide de fusionner (ai ou human), tours de corrections, qui remixe le travail qui échoue encore (un agent, auto ou off)
 ;; :review (:watch nil :every 10)  ; t : relire les nouvelles pull requests de GitHub toutes les 10 minutes
 ;; :brain (:paths (\"~/Notes\") :agents (\"local\"))  ; vos notes, en lecture seule, pour ces agents
 ;;   avec :grow \"~/Notes/kiAI\" dans :brain, kiAI ajoute ce qu'il a appris à ce dossier, et seulement là
 ;; :lessons (:learn t :give 3 :writer \"local\")  ; leçons tirées de ce que les vérifications ont renvoyé : les apprendre, combien en reçoit l'implémenteur, qui les rédige (off : les mots de la vérification)
 ;; :roles (:architect \"claude\" :implementer \"codex\" :researcher \"gemini\" :reviewer \"claude\")
 ;; :agents (:claude (:permissions \"ask\"      ; ask: vous décidez / allow: toujours
 ;;                   :mode \"acceptEdits\"))   ; mode de session ACP
 )
"

 "# Project memory\n\nDecisions, open issues, experiments, research and notes left by kiAI and its agents.\nOne Markdown file each, so they are committed and versioned with the code.\n"
 "# Mémoire du projet\n\nDécisions, problèmes ouverts, expériences, recherches et notes laissées par kiAI et ses agents.\nUn fichier Markdown par entrée, pour qu'elles soient commitées et versionnées avec le code.\n"

 "Stopped because kiAI restarted.  Send more to go on."
 "Arrêtée car kiAI a redémarré.  Envoyez la suite pour continuer."

 "Could not prepare the task: %s"
 "Impossible de préparer la tâche : %s"

 "The changes of %s conflicted and were not merged: %s"
 "Les modifications de %s sont en conflit et n'ont pas été fusionnées : %s"

 "Could not start the agent: %s"
 "Impossible de démarrer l'agent : %s"

 "The agent stopped (%s)"
 "L'agent s'est arrêté (%s)"

 "Other tasks wait for this task"
 "D'autres tâches attendent cette tâche"

 "The agent's process ended.  %s"
 "Le processus de l'agent s'est terminé.  %s"

 "Permission"
 "Autorisation"

 "Allowed automatically: %s"
 "Autorisé automatiquement : %s"

 "Comparing needs at least two agents"
 "Une comparaison nécessite au moins deux agents"

 "Compare %s: %s"
 "Comparaison %s : %s"

 "Compare: %s"
 "Comparaison : %s"

 "This task has no branch yet"
 "Cette tâche n'a pas encore de branche"

 "A task that is still working cannot be adopted"
 "Une tâche encore en cours ne peut pas être intégrée"

 "Adopted into %s (%s)"
 "Intégrée dans %s (%s)"

 "Adopted “%s” into %s"
 "« %s » intégrée dans %s"

 "Extension %s was loaded"
 "Extension %s chargée"

 "Extension %s was not loaded"
 "Extension %s non chargée"

 "kiAI %s: checking the setup"
 "kiAI %s : vérification de la configuration"

 " (29.1 or later is needed)"
 " (29.1 ou ultérieur requis)"

 "Startup"
 "Démarrage"

 "%s s"
 "%s s"

 "kiAI's Lisp"
 "Lisp de kiAI"

 "Kernel and agents"
 "Noyau et agents"

 "not found"
 "introuvable"

 "Kernel"
 "Noyau"

 "%s runs kiai-kernel.el"
 "%s exécute kiai-kernel.el"

 "ready"
 "prêt"

 "This project"
 "Ce projet"

 "%s (its kernel is running)"
 "%s (son noyau est en cours d'exécution)"

 "%s (its kernel is not running yet)"
 "%s (son noyau n'est pas encore démarré)"

 "Settings"
 "Réglages"

 "Other"
 "Autres"

 "Errors at startup"
 "Erreurs au démarrage"

 "none"
 "aucune"

 "What needs you next"
 "Élément suivant à traiter"

 "Questions waiting for you, then finished tasks you have not seen"
 "Les questions qui vous attendent, puis les tâches terminées que vous n'avez pas vues"

 "Sidebar"
 "Barre latérale"

 "The agents of every connected project"
 "Les agents de tous les projets connectés"

 "Ask about where you are, in a window from the top"
 "Poser une question sur l'endroit où vous êtes, dans une fenêtre en haut"

 "Go to a task..."
 "Aller à une tâche..."

 "Board"
 "Tableau"

 "The tasks and questions of this project"
 "Les tâches et questions de ce projet"

 "New task..."
 "Nouvelle tâche..."

 "Ask about the selection..."
 "Poser une question sur la sélection..."

 "Plan..."
 "Planifier..."

 "Compare agents..."
 "Comparer des agents..."

 "Answer a question"
 "Répondre à une question"

 "Search memory..."
 "Rechercher dans la mémoire..."

 "Record in memory..."
 "Enregistrer dans la mémoire..."

 "Extensions folder"
 "Dossier des extensions"

 "Check the setup"
 "Vérifier la configuration"

 "Open my settings"
 "Ouvrir mes réglages"

 "kiAI: bad message from kernel: %S"
 "kiAI: message invalide du noyau : %S"

 "kiAI: %s timed out"
 "kiAI: délai dépassé pour %s"

 "kiAI needs a git repository"
 "kiAI nécessite un dépôt git"

 "kiAI: the kernel did not start; see %s"
 "kiAI: le noyau n'a pas démarré ; voir %s"

 "kiAI project: "
 "Projet kiAI : "

 "unavailable"
 "indisponible"

 "needs setup"
 "à configurer"

 "%d working"
 "%d en cours"

 "No task here"
 "Aucune tâche ici"

 "No task %s"
 "Aucune tâche %s"

 "No tasks"
 "Aucune tâche"

 "kiAI: started %s"
 "kiAI: %s démarrée"

 "kiAI: stopped %s"
 "kiAI: %s arrêtée"

 "kiAI: deleted %s"
 "kiAI: %s supprimée"

 "kiAI: adopted %s as %s"
 "kiAI: %s intégrée en tant que %s"

 "kiAI: no changes yet"
 "kiAI: aucune modification pour l'instant"

 "Task %s has no worktree yet"
 "La tâche %s n'a pas encore de worktree"

 "Copied %s"
 "Copié : %s"

 "No permission requests"
 "Aucune demande d'autorisation"

 "Answer: "
 "Réponse : "

 "The separator line is missing"
 "La ligne de séparation est absente"

 "Nothing to send"
 "Rien à envoyer"

 "Write the goal below the separator"
 "Écrivez l'objectif sous la ligne de séparation"

 "Discard this text? "
 "Abandonner ce texte ? "

 "Comparison: "
 "Comparaison : "

 "Prompt"
 "Consigne"

 "No file for %s"
 "Aucun fichier pour %s"

 "No record here"
 "Aucun enregistrement ici"

 "Search memory: "
 "Rechercher dans la mémoire : "

 "Kind (empty for all): "
 "Type (vide pour tous) : "

 "Record: "
 "Enregistrement : "

 "Kind: "
 "Type : "

 "kiAI: %s proposed extension %s — review it in %s"
 "kiAI: %s propose l'extension %s ; examinez-la dans %s"

 "kiAI: loaded %s"
 "kiAI: %s chargé"

 "kiAI: removed %s"
 "kiAI: %s supprimé"

 "Task: "
 "Tâche : "

 "Nothing here"
 "Rien ici"

 "Not a connected project"
 "Ce n'est pas un projet connecté"

 "%s is not waiting for you"
 "%s ne vous attend pas"

 "Write the request below the separator"
 "Écrivez la demande sous la ligne de séparation"

 "Not a task"
 "Ce n'est pas une tâche"

 "Put a .gguf model in ~/.kiai/models, or set :local (:model \"...\") in config.eld"
 "Placez un modèle .gguf dans ~/.kiai/models, ou définissez :local (:model \"...\") dans config.eld"

 "The model %s does not exist"
 "Le modèle %s n'existe pas"

 "Install llama.cpp (%s) for llama-server"
 "Installez llama.cpp (%s) pour llama-server"

 "llama-server did not start in %d minutes%s; see %s"
 "llama-server n'a pas démarré en %d minutes%s ; voir %s"

 " (the computer is busy: a load of %.0f on %d cores)"
 " (l'ordinateur est occupé : charge de %.0f sur %d cœurs)"

 "llama-server stopped while it was starting. The end of %s:\n\n%s"
 "llama-server s'est arrêté pendant son démarrage. La fin de %s :\n\n%s"

 "The local model could not run (%s), so kiAI ran only the project's tests; no one read the code."
 "Le modèle local n'a pas pu tourner (%s) : kiAI n'a lancé que les tests du projet ; personne n'a lu le code."

 "Local model: %d steps, read %d new tokens at %.0f/s (%d more from the cache), wrote %d at %.1f/s, %.0f s"
 "Modèle local : %d étapes, %d nouveaux jetons lus à %.0f/s (%d de plus depuis le cache), %d écrits à %.1f/s, %.0f s"

 "Local model: %s"
 "Modèle local : %s"

 "kiAI: stopped the local model"
 "kiAI: modèle local arrêté"

 "kiAI: the local model is not running"
 "kiAI: le modèle local n'est pas lancé"

 "Verify"
 "Vérifier"

 "%s found problems in %s: see %s"
 "%s a trouvé des problèmes dans %s : voir %s"

 "passed"
 "validé"

 "found problems"
 "problèmes trouvés"

 "checking"
 "vérification"

 "no verdict"
 "sans verdict"

 "named in :roles"
 "désigné dans :roles"

 "named in :verify"
 "nommé dans :verify"

 "runs on this computer"
 "s'exécute sur cet ordinateur"

 "the least busy that can run"
 "le moins occupé parmi ceux qui peuvent s'exécuter"

 "%s is busy"
 "%s est occupé"

 "%s cannot run now"
 "%s ne peut pas s'exécuter pour l'instant"

 "in a session of its own"
 "dans sa propre session"

 "%d tasks at work"
 "%d tâches en cours"

 "Started: %s"
 "Démarré : %s"

 "Stopped by a person"
 "Arrêté manuellement"

 "Autopilot"
 "Pilote automatique"

 "Stopped: %s"
 "Arrêté : %s"

 "Opened by the kiAI autopilot (run %s)."
 "Ouverte par le pilote automatique de kiAI (exécution %s)."

 "Opened issue %s"
 "Issue %s ouverte"

 "chosen by a person"
 "choisi manuellement"

 "No agent can work now"
 "Aucun agent ne peut travailler pour l'instant"

 "Implementing: %s"
 "Implémentation : %s"

 "The implementer stopped (%s)"
 "L'agent d'implémentation s'est arrêté (%s)"

 "The implementer changed nothing"
 "L'agent d'implémentation n'a rien modifié"

 "The fix changed nothing"
 "La correction n'a rien modifié"

 "No agent can check the work now"
 "Aucun agent ne peut vérifier le travail pour l'instant"

 "Checking: %s"
 "Vérification : %s"

 "The check passed (%s)"
 "Vérification réussie (%s)"

 "The check found problems"
 "La vérification a trouvé des problèmes"

 "The check %s gave no verdict"
 "La vérification %s n'a rendu aucun verdict"

 "The check %s did not finish (%s)"
 "La vérification %s ne s'est pas terminée (%s)"

 "%s, and %d rounds of fixes are used up"
 "%s, et les %d tours de correction sont épuisés"

 "Problems in %s, round %d"
 "Problèmes dans %s, tour %d"

 "Found by kiAI task %s (%s) for %s."
 "Trouvé par la tâche kiAI %s (%s) pour %s."

 "%s, recorded as %s; fixing, round %d"
 "%s, consigné dans %s ; correction, tour %d"

 "The work does not merge cleanly into %s: %s"
 "Le travail ne se fusionne pas proprement dans %s : %s"

 "The work has no changes against %s"
 "Le travail n'a aucune modification par rapport à %s"

 "Committed %s on %s"
 "Commit %s créé sur %s"

 "Pushed the fixes to %s"
 "Corrections poussées vers %s"

 "Opened pull request %s"
 "Pull request %s ouverte"

 "Summary"
 "Résumé"

 "Background"
 "Contexte"

 "Issue %s, taken on by the kiAI autopilot (run %s): %s implemented it and %s checked it."
 "Issue %s, prise en charge par le pilote automatique de kiAI (exécution %s) : %s l'a implémentée et %s l'a vérifiée."

 "Changes"
 "Modifications"

 "How to test"
 "Comment tester"

 "No test command is set (:test)."
 "Aucune commande de test n'est définie (:test)."

 "Related issues"
 "Issues liées"

 "Ready for you to merge: %s"
 "À vous de fusionner : %s"

 "No agent can judge the work now"
 "Aucun agent ne peut arbitrer le travail pour l'instant"

 "Judge"
 "Arbitrage"

 "Judging: %s"
 "Arbitrage : %s"

 "The judge said merge (%s)"
 "L'arbitre dit de fusionner (%s)"

 "The judge said do not merge"
 "L'arbitre dit de ne pas fusionner"

 "The judge %s gave no decision"
 "L'arbitre %s n'a rendu aucune décision"

 "Ready to merge %s into %s, but your checkout is not on it or has changes"
 "%s peut être fusionnée dans %s, mais votre copie de travail n'est pas sur cette branche ou contient des modifications"

 "Merged into %s%s"
 "Fusionné dans %s%s"

 "Autopilot %s  %s"
 "Pilote automatique %s  %s"

 "opening the issue"
 "ouverture de l'issue"

 "working"
 "en cours"

 "fixing, round %d"
 "correction, tour %d"

 "judging"
 "arbitrage"

 "merging"
 "fusion"

 "Goal for the autopilot: "
 "Objectif du pilote automatique : "

 "Agent: "
 "Agent : "

 "kiAI: autopilot %s started: %s"
 "kiAI: pilote automatique %s démarré : %s"

 "Autopilot..."
 "Pilote automatique..."

 "Take a goal to a merged pull request: issue, work, checks, review, merge"
 "Mener un objectif jusqu'à une pull request fusionnée : issue, travail, vérifications, relecture, fusion"

 "Posted a review on #%d: %s"
 "Relecture publiée sur #%d : %s"

 "Could not post the review: %s"
 "Impossible de publier la relecture : %s"

 "The review %s did not finish (%s)"
 "La relecture %s ne s'est pas terminée (%s)"

 "No agent can review now"
 "Aucun agent ne peut relire pour l'instant"

 "The head of pull request #%d (%s) could not be fetched"
 "Impossible de récupérer la tête de la pull request #%d (%s)"

 "Reviewing a pull request needs a GitHub origin and the GitHub CLI (gh)"
 "Relire une pull request demande un origin sur GitHub et la CLI GitHub (gh)"

 "Give the number of a pull request"
 "Indiquez le numéro d'une pull request"

 "Review: changes suggested"
 "Relecture : changements suggérés"

 "Review: looks good"
 "Relecture : rien à redire"


 "Judge: merge"
 "Arbitrage : fusionner"

 "What each check and the judge found is posted below, as reviews."
 "Ce qu'ont trouvé chaque vérification et l'arbitre est publié ci-dessous, sous forme de relectures."

 "Check: found problems"
 "Vérification : problèmes trouvés"

 "Check: passed"
 "Vérification : réussie"

 "Posted on %s: %s"
 "Publié sur %s : %s"

 "By %s in kiAI (task %s)."
 "Par %s dans kiAI (tâche %s)."

 "kiAI: %s is reviewing #%d; the review goes on the pull request"
 "kiAI: %s relit #%d ; la relecture sera publiée sur la pull request"

 "Pull request number: "
 "Numéro de la pull request : "

 "Review PR"
 "Relire la PR"

 "Review Pull Request..."
 "Relire une pull request..."

 "Have an agent review a pull request and comment on it"
 "Faire relire une pull request par un agent, qui la commente"

 "The review %s gave no verdict, so nothing was posted"
 "La relecture %s n'a rendu aucun verdict, rien n'a donc été publié"
 "No test command is set (`:test` in .kiai/config.eld), so kiAI ran no tests."
 "Aucune commande de test n'est définie (`:test` dans .kiai/config.eld), donc kiAI n'a lancé aucun test."
 "Tests run by kiAI (`%s`): passed in %.1f s."
 "Tests lancés par kiAI (`%s`) : réussis en %.1f s."
 "Tests run by kiAI (`%s`): failed (exit %d) in %.1f s."
 "Tests lancés par kiAI (`%s`) : échec (code %d) en %.1f s."

 "Problems in %s: %s"
 "Problèmes dans %s : %s"

 "The fix changed nothing; asking again, with the implementer's answer"
 "La correction n'a rien modifié ; nouvelle demande, avec la réponse de l'agent d'implémentation"

 "Search your notes: "
 "Chercher dans vos notes : "

 "Notes that match \"%s\""
 "Notes qui correspondent à « %s »"

 "No notes match."
 "Aucune note ne correspond."

 "No notes are set: add :brain (:paths (\"~/Notes\")) to config.eld"
 "Aucune note n'est configurée : ajoutez :brain (:paths (\"~/Notes\")) à config.eld"

 "Search my notes..."
 "Chercher dans mes notes..."

 "Search your own notes (Obsidian or another folder), read only"
 "Chercher dans vos propres notes (Obsidian ou un autre dossier), en lecture seule"
 "Local model: the reply ran past %d tokens and was cut off"
 "Modèle local : la réponse a dépassé %d jetons et a été coupée"
 "Remix"
 "Remix"
 "Remix: %s fixes a copy of the work of %s at the same time (%s)"
 "Remix : %s corrige en même temps une copie du travail de %s (%s)"
 "%s stopped (%s)"
 "%s s'est arrêté (%s)"
 "%s changed nothing"
 "%s n'a rien changé"
 "The fix of %s changed nothing"
 "La correction de %s n'a rien changé"
 "The check of %s: %s (%s)"
 "La vérification de %s : %s (%s)"
 "only it passed the check"
 "lui seul a passé la vérification"
 "Neither attempt can go on"
 "Aucune tentative ne peut continuer"
 "Keeping the work of %s (%s): %s"
 "On garde le travail de %s (%s) : %s"
 "Both attempts passed, and no agent can compare them now"
 "Les deux tentatives ont passé, et aucun agent ne peut les comparer maintenant"
 "Pick"
 "Choisir"
 "Both attempts passed the check; comparing them: %s"
 "Les deux tentatives ont passé la vérification ; comparaison : %s"
 "%s picked it"
 "%s l'a choisi"
 "The comparison %s gave no answer"
 "La comparaison %s n'a pas donné de réponse"
 "comparing two attempts"
 "comparaison de deux tentatives"
 "The work keeps falling behind %s"
 "Le travail reste en retard sur %s"
 "Brought %s into the work, which had fallen behind"
 "%s a été intégré au travail, qui avait pris du retard"
 "The work conflicts with %s, which moved on; %s resolves it (%s)"
 "Le travail est en conflit avec %s, qui a avancé ; %s le résout (%s)"
 "it passed this work before"
 "elle a déjà validé ce travail"
 "The judge said do not merge (%s)"
 "L'arbitre dit de ne pas fusionner (%s)"
 "The tests failed after %s resolved the conflicts"
 "Les tests ont échoué après que %s a résolu les conflits"
 "Running the tests on the work of %s"
 "Exécution des tests sur le travail de %s"
 "%s could not resolve the conflicts"
 "%s n'a pas pu résoudre les conflits"
 "%s resolved the conflicts in %s"
 "%s a résolu les conflits dans %s"
 "The work conflicts with %s, which moved on; %s, on this computer, resolves it (%s)"
 "Le travail est en conflit avec %s, qui a avancé ; %s, sur cet ordinateur, le résout (%s)"
 "Resolve"
 "Résoudre"
 "it passed the check first"
 "il a passé la vérification en premier"
 "The tests of %s failed; fixing, round %d"
 "Les tests de %s ont échoué ; correction, tour %d"
 "Problems in the work of %s, recorded as %s; fixing, round %d"
 "Problèmes dans le travail de %s, consignés dans %s ; correction, tour %d"
 "%s used up its %d rounds of fixes"
 "%s a épuisé ses %d tours de correction"
 "%s; fixing, round %d"
 "%s ; correction, tour %d"
 "The work has no check that passed"
 "Le travail n'a aucune vérification réussie"
 "The check passed; waiting for the judge"
 "La vérification est réussie ; en attente de l'arbitre"
 "The judge said do not merge; waiting for the check"
 "L'arbitre dit de ne pas fusionner ; en attente de la vérification"
 "The tests failed"
 "Les tests ont échoué"
 "The tests failed (%s)"
 "Les tests ont échoué (%s)"
 "The tests passed (%s)"
 "Les tests sont réussis (%s)"
 "%s did not pass, and the other attempt did"
 "%s n'a pas passé la vérification, et l'autre tentative l'a passée"
 "The agent did not start in time; starting it again"
 "L'agent n'a pas démarré à temps ; il est relancé"
 "kiAI journal, %s"
 "Journal de kiAI, %s"
 "kiAI writes here what happened in this project: one comment each time `kiai` runs, and when a batch of `kiai auto` has ended. Leave it open."
 "kiAI écrit ici ce qui s'est passé dans ce projet : un commentaire à chaque exécution de `kiai`, et quand un lot de `kiai auto` est terminé. Laissez-la ouverte."
 "Journal: written, not recorded (a dry run)"
 "Journal : écrit, non enregistré (essai)"
 "Journal: could not record it: %s"
 "Journal : impossible de l'enregistrer : %s"
 "Journal: recorded in %s"
 "Journal : enregistré dans %s"
 "_Written by %s on this computer from the facts below, which kiAI gathered._"
 "_Écrit par %s sur cet ordinateur à partir des faits ci-dessous, réunis par kiAI._"
 "Journal"
 "Journal"
 "Nothing happened since %s."
 "Rien ne s'est passé depuis %s."
 "(on this computer: no cloud tokens)"
 "(sur cet ordinateur : aucun jeton du cloud)"
 "Tokens"
 "Jetons"
 "%d for `kiai auto` to take on; %d of them smaller points from checks."
 "%d pour `kiai auto` ; dont %d petits points issus des vérifications."
 "Open issues (%d)"
 "Issues ouvertes (%d)"
 "Commits (%d)"
 "Commits (%d)"
 "Stopped by a person (%d)"
 "Arrêtés par une personne (%d)"
 "Under way (%d)"
 "En cours (%d)"
 "Waiting for a person (%d)"
 "En attente d'une personne (%d)"
 "Merged (%d)"
 "Fusionnés (%d)"
 "From %s to %s."
 "Du %s au %s."
 "Until %s."
 "Jusqu'au %s."
 "%d rounds of fixes, %.0f min"
 "%d tours de corrections, %.0f min"
 "Merged into %s by the kiAI autopilot (run %s)."
 "Fusionné dans %s par le pilote automatique de kiAI (exécution %s)."
 "Smaller points, for later: %s"
 "Petits points, pour plus tard : %s"
 "Could not record the smaller points: %s"
 "Impossible d'enregistrer les petits points : %s"
 "Listed by kiAI task %s (%s), whose check passed the work of %s: they did not hold up its merge."
 "Relevés par la tâche %s de kiAI (%s), dont la vérification a validé le travail de %s : ils n'ont pas retenu sa fusion."
 "Follow-ups from %s"
 "Points à reprendre de %s"
 "Waiting for its turn: %s"
 "En attente de son tour : %s"
 "Kept the lines that this work and %s both added (%s)"
 "Ce travail et %s n'avaient fait qu'ajouter des lignes : celles des deux ont été gardées (%s)"
 "%s hit its usage limit and rests until %s; checking again"
 "%s a atteint sa limite d'utilisation et se repose jusqu'à %s ; nouvelle vérification"
 "The check %s did not finish (%s); checking again"
 "La vérification %s ne s'est pas terminée (%s) ; nouvelle vérification"
 "%s hit its usage limit and rests until %s; judging again"
 "%s a atteint sa limite d'utilisation et se repose jusqu'à %s ; nouveau jugement"
 "The judge %s did not finish (%s); judging again"
 "Le jugement %s ne s'est pas terminé (%s) ; nouveau jugement"
 "The agent shell of %s.  One line, one action: help lists the lines."
 "Le shell des agents de %s.  Une ligne, une action : help donne les lignes."
 "Agent shell"
 "Shell des agents"
 "One short line per action: a task for an agent, an issue for the autopilot, a search"
 "Une ligne courte par action : une tâche pour un agent, une issue pour le pilote automatique, une recherche"

 "Lesson"
 "Leçon"

 "Lessons for kiAI's agents on every project: one a line, as - lesson"
 "Leçons pour les agents de kiAI sur tous les projets : une par ligne, sous la forme - leçon"

 "kiAI lessons, %s"
 "Leçons de kiAI, %s"

 "Learned a lesson from what was sent back: %s"
 "Leçon tirée de ce qui a été renvoyé : %s"

 "Lesson: "
 "Leçon : "

 "Lesson for all your projects: "
 "Leçon pour tous vos projets : "
 "No plan B: the last %d in this project were not kept (`kiai stats')"
 "Pas de plan B : les %d derniers de ce projet n'ont pas été gardés (`kiai stats')"
 "%s changed nothing in the copy of the work"
 "%s n'a rien changé dans la copie du travail"
 "(this computer)"
 "(cet ordinateur)"
 "kiAI command (C-g to leave): "
 "Commande kiAI (C-g pour quitter) : "
 "No kiAI command on %s"
 "Aucune commande kiAI sur %s"
 "This task"
 "Cette tâche"
 "Open"
 "Ouvrir"
 "Peek"
 "Aperçu"
 "Send more"
 "Envoyer la suite"
 "Diff"
 "Différences"
 "Start or resume"
 "Démarrer ou reprendre"
 "Stop"
 "Arrêter"
 "Adopt into this branch"
 "Adopter dans cette branche"
 "Delete"
 "Supprimer"
 "Look"
 "Voir"
 "Refresh"
 "Actualiser"
 "Ask"
 "Demander"
 "Explain this"
 "Expliquer ceci"
 "Find bugs here"
 "Chercher des bogues ici"
 "Write tests for this"
 "Écrire des tests pour ceci")

(provide 'kiai-i18n-fr)
;;; kiai-i18n-fr.el ends here
