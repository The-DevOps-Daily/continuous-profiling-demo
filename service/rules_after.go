//go:build !before

package main

import (
	"regexp"
	"strings"
)

const rulesVersion = "after"

var emailRe = regexp.MustCompile(`^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$`)

func validEmail(s string) bool { return emailRe.MatchString(s) }

// Compiled once at start-up instead of on every call.
var (
	uuidSeg  = regexp.MustCompile(`/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b`)
	numSeg   = regexp.MustCompile(`/[0-9]+\b`)
	tokenSeg = regexp.MustCompile(`/[A-Za-z0-9_-]{20,}\b`)
)

func normalizeRoute(p string) string {
	if i := strings.IndexByte(p, '?'); i >= 0 {
		p = p[:i]
	}
	p = uuidSeg.ReplaceAllString(p, "/:uuid")
	p = numSeg.ReplaceAllString(p, "/:id")
	p = tokenSeg.ReplaceAllString(p, "/:token")
	return p
}

var clientRes = func() []*regexp.Regexp {
	out := make([]*regexp.Regexp, len(clientRules))
	for i, r := range clientRules {
		out[i] = regexp.MustCompile(r.pattern)
	}
	return out
}()

func clientFamily(ua string) string {
	for i, re := range clientRes {
		if re.MatchString(ua) {
			return clientRules[i].name
		}
	}
	return "other"
}
