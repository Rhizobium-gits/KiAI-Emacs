@echo off
rem Copyright (C) 2026 Auralune
rem
rem This program is free software: you can redistribute it and/or modify
rem it under the terms of the GNU General Public License as published by
rem the Free Software Foundation, either version 3 of the License, or
rem (at your option) any later version.
rem
rem This program is distributed in the hope that it will be useful,
rem but WITHOUT ANY WARRANTY; without even the implied warranty of
rem MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
rem GNU General Public License for more details.
rem
rem You should have received a copy of the GNU General Public License
rem along with this program.  If not, see <https://www.gnu.org/licenses/>.

rem kiai -- the command line of kiAI Emacs on MS-Windows, as bin/kiai is
rem elsewhere.  It runs kiai-cli.el in a batch Emacs; `kiai edit -t'
rem runs kiAI Emacs in this console, and `kiai sh -t' opens the agent
rem shell in it.  (bin/kiai opens it for `kiai sh' alone when its input
rem is a terminal; this file cannot tell a console from a pipe.)
rem
rem   KIAI_EMACS=C:\path\to\emacs.exe   the Emacs to use (default: emacs on PATH)
setlocal
set "lisp=%~dp0..\emacs"
set "emacs=%KIAI_EMACS%"
if not defined emacs for %%e in (emacs.exe) do set "emacs=%%~$PATH:e"
if not defined emacs (
  echo kiai: GNU Emacs not found ^(set KIAI_EMACS^) 1>&2
  exit /b 1
)
if /i "%~1"=="edit" if /i "%~2"=="-t" goto terminal
if /i "%~1"=="edit" if /i "%~2"=="--terminal" goto terminal
if /i "%~1"=="board" if /i not "%~2"=="-g" if /i not "%~2"=="--gui" if /i not "%~2"=="-h" if /i not "%~2"=="--help" goto board
if /i "%~1"=="sh" if /i "%~2"=="-t" goto shell
if /i "%~1"=="sh" if /i "%~2"=="--terminal" goto shell
"%emacs%" -Q --batch -L "%lisp%" -l kiai-cli -f kiai-cli-main -- %*
exit /b %errorlevel%

:terminal
shift
shift
set "files="
:collect
if "%~1"=="" goto run
set files=%files% %1
shift
goto collect
:run
"%emacs%" -nw "--init-directory=%lisp%" %files%
exit /b %errorlevel%

:shell
shift
shift
set "rest="
:shellargs
if "%~1"=="" goto shellrun
set rest=%rest% %1
shift
goto shellargs
:shellrun
"%emacs%" -nw "--init-directory=%lisp%" -f kiai-shell-command-line -- %rest%
exit /b %errorlevel%

:board
shift
set "rest="
:boardargs
if "%~1"=="" goto boardrun
set rest=%rest% %1
shift
goto boardargs
:boardrun
"%emacs%" -nw "--init-directory=%lisp%" -f kiai-board-command-line -- %rest%
exit /b %errorlevel%
