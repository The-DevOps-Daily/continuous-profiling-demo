package main

// Order matters: the first match wins (Edge and Opera also say "Chrome").
var clientRules = []struct{ name, pattern string }{
	{"bot", `(?i)(bot|crawler|spider|slurp|curl|wget|python-requests|go-http-client)`},
	{"edge", `Edg(e|A|iOS)?/[0-9.]+`},
	{"opera", `(OPR|Opera)/[0-9.]+`},
	{"firefox", `(Firefox|FxiOS)/[0-9.]+`},
	{"chrome", `(Chrome|CriOS)/[0-9.]+`},
	{"safari", `Version/[0-9.]+.*Safari/`},
	{"mobile-app", `^(okhttp|Dalvik|CFNetwork)/`},
}
