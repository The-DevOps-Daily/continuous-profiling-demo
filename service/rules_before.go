//go:build before

package main

import (
	"regexp"
	"strings"
)

const rulesVersion = "before"

var emailRe = regexp.MustCompile(`^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$`)

func validEmail(s string) bool { return emailRe.MatchString(s) }

// normalizeRoute turns /orders/123/items/9f0c...-... into /orders/:id/items/:uuid
// so that counts group by route, not by URL.
func normalizeRoute(p string) string {
	if i := strings.IndexByte(p, '?'); i >= 0 {
		p = p[:i]
	}
	p = regexp.MustCompile(`/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b`).ReplaceAllString(p, "/:uuid")
	p = regexp.MustCompile(`/[0-9]+\b`).ReplaceAllString(p, "/:id")
	p = regexp.MustCompile(`/[A-Za-z0-9_-]{20,}\b`).ReplaceAllString(p, "/:token")
	return p
}

func clientFamily(ua string) string {
	for _, r := range clientRules {
		if regexp.MustCompile(r.pattern).MatchString(ua) {
			return r.name
		}
	}
	return "other"
}
