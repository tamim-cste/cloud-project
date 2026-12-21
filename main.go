package main

import (
	"embed"
	"html/template"
	"log"
	"net/http"
	"strings"
)

//go:embed templates/*.html
var templateFiles embed.FS

//go:embed static
var staticFiles embed.FS

func main() {
	log.Println("Server listening on http://localhost:8080")
	log.Fatal(http.ListenAndServe(":8080", newHandler()))
}

func newHandler() http.Handler {
	homePage := template.Must(template.ParseFS(templateFiles, "templates/index.html"))
	statusPage := template.Must(template.ParseFS(templateFiles, "templates/status.html"))

	mux := http.NewServeMux()
	staticHandler := http.FileServerFS(staticFiles)
	mux.HandleFunc("/static/", func(w http.ResponseWriter, r *http.Request) {
		// Serve files only, not directory listings.
		if strings.HasSuffix(r.URL.Path, "/") {
			http.NotFound(w, r)
			return
		}
		staticHandler.ServeHTTP(w, r)
	})
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}

		renderPage(w, homePage)
	})

	mux.HandleFunc("/status", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/status" {
			http.NotFound(w, r)
			return
		}

		renderPage(w, statusPage)
	})

	return mux
}

func renderPage(w http.ResponseWriter, page *template.Template) {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	if err := page.Execute(w, nil); err != nil {
		log.Printf("render page: %v", err)
	}
}
