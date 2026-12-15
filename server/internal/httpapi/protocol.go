package httpapi

import (
	"net/http"
	"strings"

	"github.com/se-treasurew/PlanTree/server/internal/auth"
	"github.com/se-treasurew/PlanTree/server/internal/store"
)

func syncProtocol(r *http.Request) int {
	if strings.HasPrefix(r.URL.Path, "/api/v2/sync/") {
		return store.PlanningProtocol
	}
	return store.LegacyProtocol
}
func (api *API) syncStatus(w http.ResponseWriter, r *http.Request, identity auth.Identity) {
	s, err := api.store.Status(r.Context(), identity.UserID)
	if err != nil {
		serviceError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, s)
}
func (api *API) upgrade(w http.ResponseWriter, r *http.Request, identity auth.Identity) {
	var request store.UpgradeRequest
	if !decode(w, r, 4096, &request) {
		return
	}
	s, err := api.store.Upgrade(r.Context(), identity.UserID, request)
	if err != nil {
		serviceError(w, r, err)
		return
	}
	// Wake all streams so already-connected legacy clients leave promptly.
	api.hub.publish(identity.UserID, "", s.LatestSeq)
	writeJSON(w, http.StatusOK, s)
}
