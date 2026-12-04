FROM golang:1.26-alpine AS builder
WORKDIR /src
COPY rules_data ./rules_data
COPY backend ./backend
WORKDIR /src/backend
RUN go mod download
RUN CGO_ENABLED=0 GOOS=linux go build -o /out/title-quest-api ./cmd/api

FROM alpine:3.21
RUN apk --no-cache add ca-certificates tzdata
WORKDIR /app
COPY --from=builder /src/rules_data ./rules_data
COPY --from=builder /out/title-quest-api ./title-quest-api
ENV RULES_DATA_DIR=/app/rules_data
EXPOSE 8080
CMD ["./title-quest-api"]