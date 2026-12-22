/* kiAI Emacs.app's executable: run the GNU Emacs in this bundle with kiAI's
   Emacs Lisp as its init directory.  Everything else is Emacs.

   Contents/MacOS/kiai-emacs   this program
   Contents/MacOS/Emacs   the Emacs launcher from Emacs.app (picks the binary
                          for this Mac and the login shell's environment)
   Contents/Resources/kiai/   early-init.el, init.el, kiai.el, lisp/      */

#include <limits.h>
#include <mach-o/dyld.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(int argc, char **argv) {
    char exe[PATH_MAX], real[PATH_MAX];
    uint32_t size = sizeof exe;
    if (_NSGetExecutablePath(exe, &size) != 0 || !realpath(exe, real)) {
        fprintf(stderr, "kiAI: cannot find its own path\n");
        return 1;
    }
    char *slash = strrchr(real, '/');   /* .../Contents/MacOS/kiai-emacs */
    if (!slash) return 1;
    *slash = '\0';

    char emacs[PATH_MAX], init[PATH_MAX + 32];
    snprintf(emacs, sizeof emacs, "%s/Emacs", real);
    *strrchr(real, '/') = '\0';          /* .../Contents */
    snprintf(init, sizeof init, "--init-directory=%s/Resources/kiai", real);

    char **args = calloc((size_t)argc + 2, sizeof *args);
    if (!args) return 1;
    args[0] = emacs;
    args[1] = init;
    for (int i = 1; i < argc; i++) args[i + 1] = argv[i];
    execv(emacs, args);
    perror("kiAI: cannot start Emacs");
    return 1;
}
