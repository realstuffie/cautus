#!/bin/sh
# cautus-backup: back up and restore a Cautus (Wazuh based) manager.
#
# Added for Cautus, December 2026. Distributed under the GNU General Public
# License (version 2), like the rest of this repository.
#
# This file is installed as the cautus-backup command and is also copied into
# the package preinst, so it must stay POSIX sh and prefix its names with cb_.
# The preinst calls these functions inside "if", where "set -e" has no effect,
# so every step checks for failure itself.

cb_default_home="/var/ossec"
cb_config_paths="etc api/configuration integrations active-response/bin agentless"
cb_data_paths="logs queue var/db"

cb_error() {
    echo "cautus-backup: $*" >&2
}

cb_backup_dir() {
    echo "${CAUTUS_BACKUP_DIR:-/var/backups/cautus}"
}

cb_manager_running() { # home
    [ -x "$1/bin/wazuh-control" ] || return 1
    "$1/bin/wazuh-control" status 2>/dev/null | grep -q "is running"
}

# Prints the path of the new archive.
cautus_backup_create() ( # home label [full]
    cb_home="$1"
    cb_label="$2"
    cb_full="${3:-no}"
    cb_dir="$(cb_backup_dir)"

    [ -d "$cb_home/etc" ] || { cb_error "no installation found in $cb_home"; exit 1; }
    case "$cb_label" in
        ""|*[!A-Za-z0-9._-]*) cb_error "the label may only use letters, numbers, '.', '_' and '-'"; exit 1 ;;
    esac

    cb_paths="$cb_config_paths"
    if [ "$cb_full" = "yes" ]; then
        if cb_manager_running "$cb_home"; then
            cb_error "stop the manager before a full backup, so that the databases are consistent"
            exit 1
        fi
        cb_paths="$cb_paths $cb_data_paths"
    fi

    cb_found=""
    for cb_path in $cb_paths; do
        if [ -e "$cb_home/$cb_path" ]; then
            cb_found="$cb_found $cb_path"
        fi
    done

    # The archive holds agent keys and certificates: readable by its owner only.
    umask 077
    mkdir -p "$cb_dir" && chmod 700 "$cb_dir" || { cb_error "cannot create $cb_dir"; exit 1; }

    # Require room for the uncompressed size plus 10 MiB.
    cb_need=$(cd "$cb_home" && du -skc $cb_found | awk 'END { print $1 }')
    cb_free=$(df -Pk "$cb_dir" | awk 'NR == 2 { print $4 }')
    case "$cb_need:$cb_free" in
        :*|*:|*[!0-9:]*) cb_error "cannot check the free space in $cb_dir"; exit 1 ;;
    esac
    if [ "$cb_free" -lt $((cb_need + 10240)) ]; then
        cb_error "not enough space in $cb_dir: need $((cb_need + 10240)) KiB, have $cb_free KiB"
        exit 1
    fi

    cb_stamp=$(date -u +%Y%m%dT%H%M%SZ)
    cb_file="$cb_dir/cautus-$cb_label-$cb_stamp.tar.gz"
    if [ -e "$cb_file" ]; then
        cb_file="$cb_dir/cautus-$cb_label-$cb_stamp-$$.tar.gz"
    fi
    cb_partial="$cb_file.partial"
    trap 'rm -f "$cb_partial"' EXIT INT TERM

    cb_status=0
    tar -C "$cb_home" -czpf "$cb_partial" $cb_found || cb_status=$?
    # GNU tar returns 1 when a file changed while it was read; the file is still stored.
    if [ "$cb_status" -gt 1 ]; then
        cb_error "tar failed with status $cb_status"
        exit 1
    fi
    tar -tzf "$cb_partial" > /dev/null || { cb_error "the new archive cannot be read back"; exit 1; }
    mv "$cb_partial" "$cb_file" || { cb_error "cannot save $cb_file"; exit 1; }
    echo "$cb_file"
)

cautus_backup_list() (
    cb_dir="$(cb_backup_dir)"
    for cb_file in "$cb_dir"/cautus-*.tar.gz; do
        [ -f "$cb_file" ] || continue
        du -h "$cb_file"
    done
)

# Overwrites files with the copies in the archive. Newer extra files are kept.
cautus_backup_restore() ( # home archive [force]
    cb_home="$1"
    cb_archive="$2"
    cb_force="${3:-no}"

    [ -d "$cb_home" ] || { cb_error "no installation found in $cb_home"; exit 1; }
    [ -f "$cb_archive" ] || { cb_error "no such archive: $cb_archive"; exit 1; }
    cb_list=$(tar -tzf "$cb_archive") || { cb_error "cannot read $cb_archive"; exit 1; }

    # Accept only relative paths inside the directories that a backup contains.
    cb_bad=$(printf '%s\n' "$cb_list" |
        awk '/(^|\/)\.\.(\/|$)/ || !/^(etc|api\/configuration|integrations|active-response\/bin|agentless|logs|queue|var\/db)(\/|$)/')
    if [ -n "$cb_bad" ]; then
        cb_error "refusing to restore, unexpected paths in the archive:"
        printf '%s\n' "$cb_bad" | head -n 5 >&2
        exit 1
    fi

    if [ "$cb_force" != "yes" ] && cb_manager_running "$cb_home"; then
        cb_error "stop the manager before restoring (or use --force)"
        exit 1
    fi

    cb_safety=$(cautus_backup_create "$cb_home" before-restore) ||
        { cb_error "could not save the current files, nothing restored"; exit 1; }
    echo "cautus-backup: current configuration saved to $cb_safety"
    tar -C "$cb_home" -xzpf "$cb_archive" || { cb_error "restore failed"; exit 1; }
    echo "cautus-backup: restored $cb_archive"
)

cb_usage() {
    cat <<USAGE
Usage: cautus-backup create [--full] [--label NAME]
       cautus-backup list
       cautus-backup restore [--force] ARCHIVE

create   saves the configuration, keys, rules and custom scripts.
         --full also saves logs and databases (stop the manager first).
restore  puts the saved files back, after saving the current configuration.

CAUTUS_HOME        installation directory (default: $cb_default_home)
CAUTUS_BACKUP_DIR  where archives are kept (default: /var/backups/cautus)
USAGE
}

cb_main() {
    cb_home="${CAUTUS_HOME:-$cb_default_home}"
    cb_command="${1:-}"
    [ $# -gt 0 ] && shift

    case "$cb_command" in
        create)
            cb_full=no
            cb_label=manual
            while [ $# -gt 0 ]; do
                case "$1" in
                    --full) cb_full=yes; shift ;;
                    --label) [ $# -ge 2 ] || { cb_usage >&2; return 2; }; cb_label="$2"; shift 2 ;;
                    *) cb_usage >&2; return 2 ;;
                esac
            done
            cautus_backup_create "$cb_home" "$cb_label" "$cb_full"
            ;;
        list)
            cautus_backup_list
            ;;
        restore)
            cb_force=no
            if [ "${1:-}" = "--force" ]; then cb_force=yes; shift; fi
            [ $# -eq 1 ] || { cb_usage >&2; return 2; }
            cautus_backup_restore "$cb_home" "$1" "$cb_force"
            ;;
        -h|--help|help)
            cb_usage
            ;;
        *)
            cb_usage >&2
            return 2
            ;;
    esac
}

if [ "${CAUTUS_BACKUP_EMBEDDED:-no}" != "yes" ]; then
    cb_main "$@"
fi
