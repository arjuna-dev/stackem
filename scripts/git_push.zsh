# Route ordinary pushes through the preflight only in enabled repositories.
function git() {
  if (( $# == 1 )) && [[ "$1" == push ]] && command git config --bool --get stackem.useSafePush >/dev/null 2>&1; then
    if [[ "$(command git config --bool --get stackem.useSafePush)" == true ]]; then
      command git safe-push
      return $?
    fi
  fi
  command git "$@"
}
