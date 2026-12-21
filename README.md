# chihyoa.github.io

Personal academic site **and CV, generated from one source**: the YAML files in `_data/`.

- The homepage (`index.html`) shows a condensed view: bio, publications, one-line experience, etc.
- The CV (`cv/main.tex` → `assets/CV_Chihyo_Ahn.pdf`) shows everything, including detailed bullets,
  skills, and extracurriculars.

On every push to `master`, GitHub Actions rebuilds the CV PDF and deploys the site
(`.github/workflows/deploy.yml`). One-time setup: **Settings → Pages → Source: GitHub Actions**.

## Updating content

Edit the YAML in `_data/` (on GitHub with the pencil icon, or locally). Never edit `cv/main.tex` by hand.

| File | Homepage | CV |
| --- | --- | --- |
| `profile.yml` | name, photo, buttons, bio, interests | header (incl. phone), Research Interests |
| `publications.yml` | grouped by `area` | grouped by `type` (conference/journal, workshop, preprint) |
| `experience.yml` | `industry` (with `summary`), `research` as one-liners | all groups with full `details` bullets |
| `education.yml`, `talks.yml`, `service.yml`, `teaching.yml` | ✓ | ✓ |
| `honors.yml` | entries without `web: false` | all |
| `skills.yml` | — | ✓ |
| `news.yml` | optional News section | — |

Adding a paper = copy a block in `publications.yml`, edit it, push. Your name is highlighted automatically
(`author_names` in `profile.yml`).

## Building locally

```sh
ruby cv/build.rb          # regenerate cv/main.tex
ruby cv/build.rb --pdf    # ... and compile assets/CV_Chihyo_Ahn.pdf (needs `tectonic` or latexmk)
ruby cv/build.rb --pdf --private   # application copy with cv/private.yml (e.g. phone) -> cv/CV_Chihyo_Ahn_private.pdf
```

`cv/private.yml` and the private PDF are git-ignored, so they never reach GitHub or the website.
The application copy also leaves out skills marked `application: false` in `_data/skills.yml`.

`cv/cv.tex.erb` is the LaTeX layout (RenderCV-style); `cv/build.rb` fills it from `_data/`.
Only the Ruby standard library is used.

## Layout

```
_data/                 all content (single source for site + CV)
index.html             homepage sections
_layouts/default.html  page shell: <head>, nav, footer
assets/css/style.css   styling (light + dark)
cv/cv.tex.erb          CV template      cv/build.rb  CV generator      cv/main.tex  generated
about.html, publication.html  redirects from old URLs
```
