FROM golang:1.24-alpine AS build

WORKDIR /src
COPY go.mod ./
COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o /cloud-project .

FROM scratch
COPY --from=build /cloud-project /cloud-project
USER 65532:65532
EXPOSE 8080
ENTRYPOINT ["/cloud-project"]
