// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The parts of remove.sh, the app's Remove in sh for brew's zap (HookSet.removeScript puts them together); apart from
// Hook.swift so each file stays within its length limit.
import Foundation

extension HookSet {
    /// remove.sh's reader for a file plutil cannot read and cmdof, which reads a status line command through plutil or
    /// else that reader (kept apart so removeScript stays readable).
    static let removeReader = """
        # reads one file's statusLine for cmdof and the saved entry, when plutil cannot read the file at all: plutil refuses
        # a \\u0000 in a string that JSON.parse and the app take (code review 01.12.2026). y and the value, n for none, e when
        # the file cannot be read
        READ='\(SettingsText.zapReadScript)'
        # the command of a file's status line entry: 0 and the command, 1 when it has none, 2 when the file cannot be read
        cmdof() {
          /usr/bin/plutil -extract statusLine.command raw -o - "$1" 2>/dev/null && return 0
          /usr/bin/plutil -convert json -o - "$1" >/dev/null 2>&1 && return 1
          R=$(/usr/bin/osascript -l JavaScript -e "$READ" "$1" cmd 2>/dev/null) || return 2
          case "$R" in y*) printf '%s' "${R#y}"; return 0 ;; n) return 1 ;; *) return 2 ;; esac
        }
        # the entry saved at install, as JSON: 0 and the entry, 1 when it holds none, 2 when it cannot be read (recheck
        # 01.12.2026: a saved entry dropped without a word is the user's own status line lost)
        savedof() {
          /usr/bin/plutil -extract statusLine json -o - "$1" 2>/dev/null && return 0
          /usr/bin/plutil -convert json -o - "$1" >/dev/null 2>&1 && return 1
          R=$(/usr/bin/osascript -l JavaScript -e "$READ" "$1" json 2>/dev/null) || return 2
          case "$R" in y*) printf '%s' "${R#y}"; return 0 ;; n) return 1 ;; *) return 2 ;; esac
        }
        # no command read from $2: nothing to do, unless the file cannot be read (closed, or JSON that neither plutil nor
        # JSON.parse takes) while it may hold the entry $3, as is or with its slashes escaped; then the zap stops (recheck
        # 01.12.2026)
        # the folder the file at the end of a chain of links lies in (the file's own folder when it is no link); 1 for a loop
        linkdir() {
          D=$(/usr/bin/dirname "$1"); F="$1"; n=0
          while L=$(/usr/bin/readlink "$F" 2>/dev/null); do
            n=$((n + 1)); [ "$n" -le 32 ] || return 1
            case "$L" in /*) F="$L" ;; *) F="$D/$L" ;; esac
            D=$(/usr/bin/dirname "$F")
          done
          printf '%s' "$D"
        }
        # the file is gone, or there: 1 when the system cannot say (a loop on the way, a folder closed to search, also in
        # the links of the folders above it), as Remove reads stat's error; only the end of the message is matched, as
        # it holds the path (rechecks of F-97, 01.12.2026)
        gone() { case "$(LC_ALL=C /usr/bin/stat -L "$1" 2>&1 >/dev/null)" in ""|*": No such file or directory"|*": Not a directory") return 0 ;; *) return 1 ;; esac; }
        unsaved() {
          echo "tokenpanda: could not read the entry saved at install in $1, the status line entry in $2 is still there; click Remove the status line entry in tokenpanda's Settings, or remove it by hand" >&2
          FAIL=1
        }
        nocmd() {
          # as JSON keeps it: a backslash doubled (an apostrophe in the path), then with each slash escaped too
          E=$(printf '%s' "$3" | /usr/bin/sed 's#\\\\#\\\\\\\\#g'); F=$(printf '%s' "$E" | /usr/bin/sed 's#/#\\\\/#g')
          if [ ! -r "$2" ] || { [ "$1" = 2 ] && { /usr/bin/grep -qF -- "$3" "$2" || /usr/bin/grep -qF -- "$E" "$2" \
              || /usr/bin/grep -qF -- "$F" "$2"; } 2>/dev/null; }; then
            echo "tokenpanda: could not read $2, a status line entry in it may still be there" >&2
            FAIL=1
          else
            keepsaved "$2" "$4"
          fi
        }
        # $1 no longer holds tokenpanda's entry (gone, another command, or a file broken without it), so the entry
        # saved at install in $2 is not put back, and the zap would trash it with the data folder: a copy goes beside
        # $1, owner only, a file already there is never written over, and the run says where (audit F-110). Nothing
        # when the saved file holds no status line; when the copy cannot be made the data folder stays, the zap stops.
        keepsaved() {
          [ -f "$2" ] || return 0
          savedof "$2" >/dev/null; r=$?
          [ "$r" = 1 ] && return 0
          D=$(/usr/bin/dirname "$1"); K="$D/statusline-before-tokenpanda.json"
          if [ -e "$K" ] || [ -L "$K" ]; then
            # an equal copy there, also one an earlier run made under another name, is named and no other made (R9-4)
            for X in "$K" "$D"/statusline-before-tokenpanda-*.json; do
              if [ -f "$X" ] && [ ! -L "$X" ] && /usr/bin/cmp -s "$2" "$X"; then
                echo "tokenpanda: the status line you had before Install is kept in $X"
                return 0
              fi
            done
            K="$D/statusline-before-tokenpanda-$$.json"
          fi
          if (set -C; umask 077; : > "$K") 2>/dev/null; then
            if /bin/cat "$2" >> "$K" 2>/dev/null; then
              echo "tokenpanda: the status line you had before Install is kept in $K;" \
                "put its statusLine back into $1 to use it again"
              return 0
            fi
            /bin/rm -f "$K" 2>/dev/null
          fi
          echo "tokenpanda: could not keep the status line you had before Install beside $1, it stays in $2;" \
            "make $D writable and run the zap again" >&2
          FAIL=1
        }
        """

    /// The end of remove.sh's restore(): what the run did, said once (kept apart so removeScript stays readable).
    static let removeVerdict = """
          changed=""
          [ -n "$ok" ] || same || changed=1
          cleanup
          if now=$(cmdof "$S"); then
            :
          elif [ "$?" = 2 ] && [ -f "$S" ]; then
            # a file that cannot be read now (another writer midway, or broken): count the entry as still there
            now="$OURS"
          else
            now=""
          fi
          if [ -n "$changed" ] && [ "$now" != "$OURS" ]; then
            # another writer changed the file after it was read and took the entry out itself: nothing left to do
            echo "tokenpanda: status line entry no longer in $S (another writer changed the file meanwhile)"
            keepsaved "$S" "$B"
            return 0
          fi
          if [ -n "$changed" ]; then
            # another writer changed the file after it was read: nothing to make writable, a second run goes through
            echo "tokenpanda: $S changed while the zap was editing it, its status line entry is still there; run the zap again" >&2
            FAIL=1
            return 0
          fi
          if [ -z "$ok" ] && [ -z "$OUT" ]; then
            # neither the JavaScript nor plutil gave an edited text: nothing was written (code review 01.12.2026)
            echo "tokenpanda: could not edit $S, its status line entry is still there" >&2
            FAIL=1
            return 0
          fi
          if [ -z "$ok" ] && [ ! -w "$(/usr/bin/dirname "$T")" ]; then
            # the edit always goes through a new file renamed over the old one, never a write over the file in place,
            # so a stop or a full disk can never leave it cut short; a folder closed to writing takes no new file
            # (recheck 30.11.2026)
            echo "tokenpanda: could not write $S, its folder is closed to writing; its status line entry is still there. Make $(/usr/bin/dirname "$T") writable and run the zap again" >&2
            FAIL=1
            return 0
          fi
          if [ -z "$ok" ] || [ "$now" = "$OURS" ]; then
            echo "tokenpanda: could not write $S, its status line entry is still there" >&2
            FAIL=1
            return 0
          fi
          if [ -f "$B" ] && [ "$(/usr/bin/plutil -extract createdSettings raw -o - "$B" 2>/dev/null)" = "true" ] \\
             && [ "$(/usr/bin/plutil -convert json -o - "$S" 2>/dev/null)" = "{}" ]; then
            T=$(/usr/bin/readlink -f "$S" 2>/dev/null) || T="$S"
            # before-delete
            # still the empty object just checked, not a file another writer filled meanwhile
            [ "$(/usr/bin/plutil -convert json -o - "$T" 2>/dev/null)" = "{}" ] && rm -f "$T"
          fi
          echo "tokenpanda: status line entry removed from $S"
        }
        """

    /// remove.sh's start: what it does, the edit, the readers and the clean up (apart so removeScript stays short).
    static let removeHead = """
        #!/bin/sh
        # tokenpanda's Remove without the app, written by the app at Install and Remove. brew uninstall --zap runs it
        # before it trashes this folder. For each settings.json: only while its statusLine still runs tokenpanda's script,
        # put back the entry saved at install, or remove the key; delete the file if Install created it and it is empty.
        # Only the statusLine member is changed, the rest of the file kept as it is, by the JavaScript below (osascript,
        # part of macOS), written to a temporary file next to it and renamed over it (a link stays a link: the file it
        # points at is written); plutil, which writes the whole file on one line in its own key order, only when that
        # edit fails, and through the same renamed file. The file is never written over in place, so it is never left
        # cut short. When the entry is still there afterwards it says so and the script exits 1.
        EDIT='\(SettingsText.zapScript)'
        FAIL=0
        \(removeReader)
        # the check copy (in the temp folder) and the temp file this run made next to the file being edited; both go on every exit, also when the zap is stopped
        # (code review CR-1 and its recheck, 26.11.2026)
        RD=""; NW=""
        cleanup() { [ -z "$RD" ] || /bin/rm -f "$RD" 2>/dev/null; [ -z "$NW" ] || /bin/rm -f "$NW" 2>/dev/null; RD=""; NW=""; }
        trap cleanup EXIT
        trap 'cleanup; exit 1' INT TERM HUP
        """

    /// The start of remove.sh's restore(): the checks before an edit and the copy it checks against.
    static let removeRestore = """
        restore() {
          S="$1"; OURS="$2"; B="$3"
          if [ ! -f "$S" ]; then
            # no file is nothing to do, nor is a folder by that name; something else by that name, or a folder on the
            # way that cannot be searched (the nearest one that exists), may still hold the entry, so the zap stops
            # (rechecks 28.11 and 30.11.2026)
            # a link: the folder its last target lies in, which may be closed to search while the link's own is not (audit
            # F-97 and its recheck); a loop of links stops the zap, as it stops the app's Remove
            if ! P=$(linkdir "$S"); then echo "tokenpanda: could not read $S, a status line entry in it may still be there" >&2; FAIL=1; return 0; fi
            while [ ! -e "$P" ] && [ "$P" != "/" ] && [ "$P" != "." ]; do P=$(/usr/bin/dirname "$P"); done
            if { [ -e "$S" ] && [ ! -d "$S" ]; } || { [ -d "$P" ] && [ ! -x "$P" ]; } || ! gone "$S"; then
              echo "tokenpanda: could not read $S, a status line entry in it may still be there" >&2
              FAIL=1
            elif [ -d "$(/usr/bin/dirname "$S")" ]; then
              # no entry to take out, but the status line saved at install would go with the data folder (R9-3)
              keepsaved "$S" "$B"
            elif [ -f "$B" ] && { savedof "$B" >/dev/null; [ "$?" != 1 ]; }; then
              echo "tokenpanda: $(/usr/bin/dirname "$S") is gone, so the status line you had before Install is not" \
                "kept beside it; it was saved in $B, which goes to the Trash with the data folder"
            fi
            return 0
          fi
          cmd=$(cmdof "$S") || { nocmd "$?" "$S" "$OURS" "$B"; return 0; }
          [ "$cmd" = "$OURS" ] || { keepsaved "$S" "$B"; return 0; }
          J=""; if [ -f "$B" ]; then J=$(savedof "$B") || { [ "$?" = 1 ] || { unsaved "$B" "$S"; return 0; }; J=""; }; fi
          T=$(/usr/bin/readlink -f "$S" 2>/dev/null) || T="$S"
          ok=""
          # a short name of its own: the file's name plus a suffix can go over the 255 byte limit (recheck 30.11.2026)
          N="$(/usr/bin/dirname "$T")/.tokenpanda-zap-$$"
          # the bytes as read: each write below goes ahead only while the file still holds them, so a change Claude Code
          # or an editor makes meanwhile is left as it is (audit F-95)
          RD=$(/usr/bin/mktemp "${TMPDIR:-/tmp}/tokenpanda-zap.XXXXXX" 2>/dev/null) \
            || RD=$(/usr/bin/mktemp /tmp/tokenpanda-zap.XXXXXX 2>/dev/null) || RD=""
          if [ -z "$RD" ]; then
            echo "tokenpanda: could not make a temporary file, the status line entry in $S is still there; run the zap again" >&2
            FAIL=1; return 0
          fi
          if ! /bin/cat "$T" > "$RD" 2>/dev/null; then
            cleanup
            if [ -r "$T" ]; then
              # the file reads, so the copy could not be written: no room in the temp folder (recheck 30.11.2026)
              echo "tokenpanda: could not copy $T into the temp folder (is the disk full?), its status line entry in $S is still there" >&2
            else
              echo "tokenpanda: could not read $T, its status line entry in $S is still there" >&2
            fi
            FAIL=1; return 0
          fi
          same() { /usr/bin/cmp -s "$RD" "$T"; }
        """

    /// The middle of remove.sh's restore(): the edit to a string, then one new file renamed over the old.
    static let removeWrite = """
          # after-read
          # the JavaScript edit, or else plutil's, both only to a string: the file itself is written once, below
          if OUT=$(/usr/bin/osascript -l JavaScript -e "$EDIT" "$T" "$J" 2>/dev/null) && [ -n "$OUT" ]; then
            OUT=${OUT%x}
          elif if [ -n "$J" ]; then
                 OUT=$(/usr/bin/plutil -replace statusLine -json "$J" -o - "$RD" 2>/dev/null && printf x)
               else
                 OUT=$(/usr/bin/plutil -remove statusLine -o - "$RD" 2>/dev/null && printf x)
               fi && [ -n "${OUT%x}" ]; then
            OUT=${OUT%x}
            # plutil ends without a line break: the file's own last one is kept (recheck 01.12.2026)
            NL=$(printf '\\n_'); NL=${NL%_}
            if [ "$(/usr/bin/tail -c 1 "$RD" | /usr/bin/od -An -tx1 | /usr/bin/tr -d ' \\n')" = "0a" ]; then
              case "$OUT" in *"$NL") ;; *) OUT="$OUT$NL" ;; esac
            fi
          else
            OUT=""
          fi
          if [ -n "$OUT" ]; then
            # the JavaScript and plutil drop a byte order mark (JSON.parse refuses one): put it back
            if [ "$(/usr/bin/head -c 3 "$T" | /usr/bin/od -An -tx1 | /usr/bin/tr -d ' \\n')" = "efbbbf" ]; then
              BOM=$(printf '\\357\\273\\277')
              case "$OUT" in "$BOM"*) ;; *) OUT="$BOM$OUT" ;; esac
            fi
            M=$(/usr/bin/stat -f %Lp "$T" 2>/dev/null) || M=600
            # only a file this run makes is ever deleted: the noclobber step makes it empty, NW names it once it exists,
            # so a stop or a failed write (a full disk) takes it away; a file already there is never named (recheck
            # 28.11.2026). Nothing is ever written over the file in place: a failed write leaves it as it was.
            MADE=""; STOP=""
            if [ ! -e "$N" ] && [ ! -L "$N" ]; then
              # a stop between making the file and naming it would leave it: held until it is named (recheck 30.11.2026)
              trap 'STOP=1' INT TERM HUP
              if (trap '' INT TERM HUP; set -C; umask 077; : > "$N") 2>/dev/null; then NW="$N"; MADE=1; fi
              trap 'cleanup; exit 1' INT TERM HUP
              if [ -n "$STOP" ]; then cleanup; exit 1; fi
            fi
            if [ -n "$MADE" ]; then
              # the output goes nowhere: bash prints what it could not write (recheck 30.11.2026)
              if (printf '%s' "$OUT" >> "$N") >/dev/null 2>&1; then
                # before-move
                # sync asks the system to write the new file out before the rename; the shell has no fsync, so it narrows the
                # chance that a power loss right after it leaves an empty file, without ruling it out (rechecks 01.12.2026)
                if /bin/chmod "$M" "$N" 2>/dev/null && /bin/sync && same && /bin/mv -f "$N" "$T" 2>/dev/null; then ok=1; NW=""; fi
              fi
              # a file this run made and did not move goes now; the cleanup before the next folder would take it too
              if [ -z "$ok" ]; then /bin/rm -f "$N" 2>/dev/null; NW=""; fi
            fi
          fi
        """
}
