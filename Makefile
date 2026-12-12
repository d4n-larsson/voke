# voke: build, test and the documentation site. VO names the vo toolchain (0.24.0 or later).
VO ?= vo
SITE_VENV := build/site-venv

.PHONY: all test check site site-serve clean
.DELETE_ON_ERROR:

all: voke

voke: src/*.vo src/vo.effects
	$(VO) build src/main.vo -o voke

# `voke help` prints the agents page: src/help.vo holds it as vo source, one string per line.
src/help.vo: site/docs/agents.md
	{ printf '# The page `voke help` prints, made from site/docs/agents.md by make: do not edit.\n\n'; \
	  printf 'export fn page() -> str {\n    let lines = [\n'; \
	  sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/^/        "/' -e '$$!s/$$/",/' -e '$$s/$$/"/' $<; \
	  printf '    ];\n    return join(lines, "\\n") + "\\n";\n}\n'; } > $@
	$(VO) fmt $@

# The whole quality gate: the build, every test, the checker and the formatter.
test: voke
	$(VO) test src/main.vo
	$(VO) check src/main.vo
	$(VO) fmt --check src/

# The documentation site into build/site, with pinned MkDocs in build/site-venv (needs the network once).
$(SITE_VENV)/.ok: site/requirements.txt site/pygments_voke/pyproject.toml site/pygments_voke/pygments_voke.py
	python3 -m venv $(SITE_VENV)
	$(SITE_VENV)/bin/pip install -q -r site/requirements.txt
	$(SITE_VENV)/bin/pip install -q --force-reinstall --no-deps ./site/pygments_voke
	touch $@

# llms-full.txt is every page of the nav, in its order, as one text file.
site: $(SITE_VENV)/.ok
	NO_MKDOCS_2_WARNING=1 $(SITE_VENV)/bin/mkdocs build -f site/mkdocs.yml
	for f in $$(grep -oE '[a-z/-]+\.md$$' site/mkdocs.yml); do cat site/docs/$$f; echo; done > build/site/llms-full.txt

site-serve: $(SITE_VENV)/.ok
	$(SITE_VENV)/bin/mkdocs serve -f site/mkdocs.yml

clean:
	rm -rf voke build tmp
