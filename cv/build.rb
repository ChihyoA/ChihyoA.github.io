#!/usr/bin/env ruby
# Builds the CV from the same data as the homepage.
#
#   ruby cv/build.rb                  # _data/*.yml + cv/cv.tex.erb  ->  cv/main.tex
#   ruby cv/build.rb --pdf            # ... and compile it into assets/CV_Chihyo_Ahn.pdf (public)
#   ruby cv/build.rb --pdf --private  # application copy -> cv/CV_Chihyo_Ahn_private.pdf
#
# --private merges cv/private.yml (git-ignored; e.g. `phone: ...`) into the profile, so personal
# details never reach the public repo or the website. The public cv/main.tex is left untouched.
# It also drops skills marked `application: false` in _data/skills.yml.
#
# Compiling uses `tectonic` (or $TECTONIC); falls back to latexmk -pdf if tectonic is missing.
# Ruby standard library only (works with the macOS system Ruby 2.6 and on GitHub Actions).

require 'yaml'
require 'erb'
require 'fileutils'
require 'tmpdir'

ROOT     = File.expand_path('..', __dir__)
TEMPLATE = File.join(ROOT, 'cv', 'cv.tex.erb')
TEX_OUT  = File.join(ROOT, 'cv', 'main.tex')
PDF_OUT  = File.join(ROOT, 'assets', 'CV_Chihyo_Ahn.pdf')
PRIVATE_YML = File.join(ROOT, 'cv', 'private.yml')
PRIVATE_PDF = File.join(ROOT, 'cv', 'CV_Chihyo_Ahn_private.pdf')

class CV
  SPECIAL = {
    '\\' => '\textbackslash{}', '{' => '\{', '}' => '\}', '&' => '\&', '%' => '\%',
    '$' => '\$', '#' => '\#', '_' => '\_', '~' => '\textasciitilde{}', '^' => '\^{}'
  }.freeze
  UNICODE = {
    '–' => '--', '—' => '---', '’' => "'", '‘' => '`', '“' => '``', '”' => "''",
    'α' => '$\alpha$', '·' => '\textperiodcentered{}', '…' => '\ldots{}', " " => '~'
  }.freeze

  attr_reader :data, :p, :warnings

  def initialize(data)
    @data = data
    @p = data.fetch('profile')
    @warnings = []
  end

  # Escape plain text for LaTeX.
  def esc(text)
    s = text.to_s.gsub(/[\\{}&%$#_~^]/) { |c| SPECIAL[c] }
    UNICODE.each { |k, v| s = s.gsub(k, v) }
    s.each_char { |c| @warnings << "non-ASCII #{c.inspect} in #{text.to_s[0, 50].inspect}" if c.ord > 127 }
    s
  end

  # Tiny Markdown subset: **bold**, [text](url).
  def md(text)
    text.to_s.split(/(\*\*.+?\*\*|\[[^\]]+\]\([^)\s]+\))/).map do |part|
      if part =~ /\A\*\*(.+)\*\*\z/ then "\\textbf{#{esc($1)}}"
      elsif part =~ /\A\[([^\]]+)\]\(([^)\s]+)\)\z/ then "\\hrefWithoutArrow{#{url($2)}}{#{esc($1)}}"
      else esc(part)
      end
    end.join
  end

  def url(u)
    u.to_s.gsub('%', '\%').gsub('#', '\#')
  end

  # Author list with my name(s) highlighted.
  def authors(list)
    names = Array(p['author_names']).sort_by { |n| -n.size }
    out = esc(list)
    return out if names.empty?
    out.gsub(Regexp.union(names.map { |n| esc(n) })) { |m| "\\me{#{m}}" }
  end

  def gap(index)
    index.zero? ? "\n" : "\n    \\vspace{0.2 cm}\n\n"
  end

  def cventry(title, subtitle, dates, location)
    "    \\cventry{#{title}}{#{subtitle}}{#{esc(dates)}}{#{esc(location)}}\n"
  end

  def bullets(items)
    items = Array(items)
    return '' if items.empty?
    lines = ["    \\begin{onecolentry}", "        \\begin{highlights}"]
    items.each do |it|
      if it.is_a?(Hash)
        lines << "            \\item #{md(it['text'])}"
        subs = Array(it['sub'])
        unless subs.empty?
          lines << '            \begin{itemize}[label=--, topsep=0.05 cm, parsep=0.05 cm, itemsep=0pt, leftmargin=12pt]'
          subs.each { |s| lines << "                \\item #{md(s)}" }
          lines << '            \end{itemize}'
        end
      else
        lines << "            \\item #{md(it)}"
      end
    end
    lines << "        \\end{highlights}" << "    \\end{onecolentry}"
    lines.join("\n") + "\n"
  end

  def contact_line
    parts = []
    parts << "{\\color{black}\\footnotesize\\faMapMarker*}\\hspace*{0.13cm}#{esc(p['location'])}" if p['location']
    if p['email']
      parts << "\\hrefWithoutArrow{mailto:#{p['email']}}{\\color{black}{\\footnotesize\\faEnvelope[regular]}\\hspace*{0.13cm}#{esc(p['email'])}}"
    end
    if p['phone']
      tel = p['phone'].gsub(/[^\d+]/, '')
      parts << "\\hrefWithoutArrow{tel:#{tel}}{\\color{black}{\\footnotesize\\faPhone*}\\hspace*{0.13cm}#{esc(p['phone'])}}"
    end
    if p['website']
      parts << "\\hrefWithoutArrow{https://#{p['website']}}{\\color{black}{\\footnotesize\\faLink}\\hspace*{0.13cm}#{esc(p['website'])}}"
    end
    linkedin = Array(p['links']).find { |l| l['icon'] == 'linkedin' && !l['url'].to_s.empty? }
    if linkedin
      shown = linkedin['url'].sub(%r{\Ahttps?://(www\.)?}, '').chomp('/')
      parts << "\\hrefWithoutArrow{#{url(linkedin['url'])}}{\\color{black}{\\footnotesize\\faLinkedin}\\hspace*{0.13cm}#{esc(shown)}}"
    end
    sep = "%\n        \\kern 0.25 cm%\n        \\AND%\n        \\kern 0.25 cm%\n"
    parts.map { |x| "        \\mbox{#{x}}" }.join(sep) + "%\n"
  end

  PUB_GROUPS = [
    ['Conference and Journal Papers', %w[conference journal]],
    ['Workshop Papers', %w[workshop]],
    ['Preprints', %w[preprint]]
  ].freeze

  def pub_groups
    PUB_GROUPS.map { |label, types| [label, data['publications'].select { |x| types.include?(x['type']) }] }
              .reject { |_, list| list.empty? }
  end

  def publication(pub)
    s = "#{authors(pub['authors'])}, ``#{esc(pub['title'])}'', \\textit{#{esc(pub['venue_full'])}}, #{pub['year']}."
    Array(pub['links']).each do |l|
      label = l['name'] == 'Paper' ? 'pdf' : l['name']
      s << " \\plink{#{url(l['url'])}}{#{esc(label)}}"
    end
    s << " (#{esc(pub['note'])})" if pub['note']
    s
  end

  # "Org, Unit" as the title when it fits on one line; otherwise the unit moves to the subtitle.
  def org_with_unit(e)
    title, sub = esc(e['org']), esc(e['role'])
    return [title, sub] unless e['unit']
    if "#{e['org']}, #{e['unit']}".size <= 60 then ["#{title}, #{esc(e['unit'])}", sub]
    else [title, "#{sub}, #{esc(e['unit'])}"]
    end
  end

  def teaching_subtitle(t)
    s = esc(t['role'])
    s << ", #{esc(t['school'])}" if t['school'] && !t['course'].to_s.include?(t['school'])
    s << " (#{esc(t['term'])})" if t['term'] && t['term'] != t['dates']
    s
  end

  def render(template)
    ERB.new(template, trim_mode: '-').result(binding)
  end
end

def compile(tex_path, pdf_out)
  Dir.mktmpdir do |dir|
    tectonic = ENV['TECTONIC'] || 'tectonic'
    ok = system(tectonic, '-X', 'compile', '--outdir', dir, tex_path, out: File::NULL) ||
         system('latexmk', '-pdf', '-interaction=nonstopmode', "-outdir=#{dir}", tex_path, out: File::NULL)
    pdf = File.join(dir, File.basename(tex_path, '.tex') + '.pdf')
    abort 'error: LaTeX compilation failed' unless ok && File.exist?(pdf)
    FileUtils.cp(pdf, pdf_out)
    puts "wrote #{pdf_out.sub(ROOT + '/', '')}"
  end
end

data = Dir[File.join(ROOT, '_data', '*.yml')].map { |f| [File.basename(f, '.yml'), YAML.load_file(f)] }.to_h
private_build = ARGV.include?('--private')

if private_build
  abort "error: #{PRIVATE_YML.sub(ROOT + '/', '')} not found (e.g. put `phone: +1 ...` in it)" unless File.exist?(PRIVATE_YML)
  data['profile'] = data['profile'].merge(YAML.load_file(PRIVATE_YML) || {})
  data['skills'] = data['skills'].reject { |x| x['application'] == false }
end

cv = CV.new(data)
tex = cv.render(File.read(TEMPLATE))
cv.warnings.uniq.each { |w| warn "warning: #{w} (may not render; add it to CV::UNICODE)" }

if private_build
  # Compile from a temp copy next to the template so nothing private lands in tracked files.
  Dir.mktmpdir do |dir|
    tex_path = File.join(dir, 'main.tex')
    File.write(tex_path, tex)
    compile(tex_path, PRIVATE_PDF)
  end
else
  File.write(TEX_OUT, tex)
  puts "wrote #{TEX_OUT.sub(ROOT + '/', '')}"
  compile(TEX_OUT, PDF_OUT) if ARGV.include?('--pdf')
end
