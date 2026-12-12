"""Pygments lexer for voke build files: the statements, the fields of a rule, the functions, strings,
booleans, pool sizes and `#` comments, as docs/SPEC.md's grammar has them."""
from pygments.lexer import RegexLexer, bygroups, words
from pygments.token import Comment, Keyword, Name, Number, Operator, Punctuation, String, Text, Whitespace

FIELDS = ("in", "out", "run", "env", "depfile", "pool", "sandbox")
FUNCTIONS = ("glob", "outputs", "stem", "dir", "base")


class VokeLexer(RegexLexer):
    name = "voke"
    aliases = ["voke"]
    filenames = ["Vokefile", "*.voke"]

    tokens = {
        "root": [
            (r"\s+", Whitespace),
            (r"#.*?$", Comment.Single),
            (r'"', String, "string"),
            (r"\b(true|false)\b", Keyword.Constant),
            (r"(rule|pool|let)(\s+)([A-Za-z_]\w*)", bygroups(Keyword, Whitespace, Name.Function)),
            (r"(for)(\s+)([A-Za-z_]\w*)(\s+)(in)\b", bygroups(Keyword, Whitespace, Name, Whitespace, Keyword)),
            (words(FIELDS, prefix=r"\b", suffix=r"(?=\s*=)"), Name.Attribute),
            (words(FUNCTIONS, prefix=r"\b", suffix=r"(?=\s*\()"), Name.Builtin),
            (r"\b\d+\b", Number.Integer),
            (r"[A-Za-z_]\w*", Name),
            (r"[+=]", Operator),
            (r"[{}()\[\],]", Punctuation),
            (r".", Text),
        ],
        "string": [
            (r'\\[nt"\\]', String.Escape),
            (r'"', String, "#pop"),
            (r'[^"\\]+', String),
            (r"\\", String),
        ],
    }
