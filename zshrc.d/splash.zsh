export SPLASH_PORT="${SPLASH_PORT:-8001}"
export SPLASH_BASE_URL="${SPLASH_BASE_URL:-http://127.0.0.1:$SPLASH_PORT}"
export SPLASH_MODEL="${SPLASH_MODEL:-unsloth/Qwen4-35B-A3B-GGUF:UD-Q4_K_XL}"
IFS= read -r SPLASH_API_KEY < "$HOME/.config/splash/api-key"
export SPLASH_API_KEY

_splash_ready() {
  curl -fsS --max-time 2 -H "Authorization: Bearer $SPLASH_API_KEY" "$SPLASH_BASE_URL/ready" >/dev/null 2>&1
}

_splash_serve() {
  command splash serve --model "$SPLASH_MODEL" \
    --port "$SPLASH_PORT" --host 0.0.0.0 \
    --allowed-host host.docker.internal --api-key "$SPLASH_API_KEY" \
    --served-model-name local-splash --announce-served-name \
    --no-webui --idle-release off --max-context 256K \
    </dev/null >/dev/null 2>&1 &!
}

sploosh() {
  if ! _splash_ready; then
    _splash_serve
    for attempt in {1..600}; do
      _splash_ready && break
      sleep 1
    done
  fi
  _splash_ready || { print -u2 "Qwen Splash did not become ready"; return 1; }
  command splash pi "$@"
}
spl() {
  if _splash_ready; then
    print "splash already ready at $SPLASH_BASE_URL"
    return 0
  fi
  _splash_serve
  for attempt in {1..600}; do
    _splash_ready && { print "splash ready at $SPLASH_BASE_URL"; return 0; }
    sleep 1
  done
  print -u2 "Qwen Splash did not become ready"
  return 1
}
alias pil='splash pi'
