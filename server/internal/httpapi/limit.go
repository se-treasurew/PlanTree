package httpapi

import (
	"sync"
	"time"
)

type countWindow struct {
	start time.Time
	count int
}

type limiter struct {
	mu      sync.Mutex
	clients map[string]countWindow
	sweep   time.Time
}

func (l *limiter) allow(key string, maxRequests int) bool {
	now := time.Now()
	l.mu.Lock()
	defer l.mu.Unlock()
	if now.Sub(l.sweep) >= time.Minute {
		for key, window := range l.clients {
			if now.Sub(window.start) >= time.Minute {
				delete(l.clients, key)
			}
		}
		l.sweep = now
	}
	window, seen := l.clients[key]
	if !seen && len(l.clients) >= 50_000 {
		return false
	}
	if !seen || now.Sub(window.start) >= time.Minute {
		window = countWindow{start: now}
	}
	if window.count >= maxRequests {
		return false
	}
	window.count++
	l.clients[key] = window
	return true
}
