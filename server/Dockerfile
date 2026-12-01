FROM golang:1.27.4-alpine@sha256:70bd7ddea8b6cbe5d6943cde279d6b67feb10cc924fb9100d1d8757c1575b280 AS build
WORKDIR /source
COPY go.mod go.sum ./
RUN go mod download
COPY cmd ./cmd
COPY internal ./internal
RUN CGO_ENABLED=0 go build -mod=readonly -trimpath -ldflags="-s -w" -o /plantree-server ./cmd/plantree-server

FROM alpine:3.24@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf
RUN addgroup -g 10001 plantree \
 && adduser -D -u 10001 -G plantree plantree \
 && install -d -o plantree -g plantree -m 0700 /data
COPY --from=build /plantree-server /usr/local/bin/plantree-server
USER 10001:10001
ENV DATA_DIR=/data PORT=8080 BIND_HOST=0.0.0.0
EXPOSE 8080
VOLUME ["/data"]
ENTRYPOINT ["/usr/local/bin/plantree-server"]
