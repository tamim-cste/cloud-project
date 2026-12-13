package main

import (
	"embed"
	"html/template"
	"log"
	"net/http"
)

// go:embed templates/index.html
//update arn in repo variable from roles in github
// update iam role for accessing codedeploy
// add iam role for github actions to access codedeploy

var templateFiles embed.FS

func main() {
	page := template.Must(template.ParseFS(templateFiles, "templates/index.html"))

	http.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}

		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		if err := page.Execute(w, nil); err != nil {
			log.Printf("render page: %v", err)
		}
	})

	log.Println("Server listening on http://localhost:8080")
	log.Fatal(http.ListenAndServe(":8080", nil))
}
