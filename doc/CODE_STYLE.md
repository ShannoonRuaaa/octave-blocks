# Code and documentation style

Use the [GNU Octave style guide](https://wiki.octave.org/Octave_style_guide)
for Octave source and [PACKAGE_LAYOUT.md](PACKAGE_LAYOUT.md) for package
organization. Editorial guides can help with prose; they do not define
Octave syntax or compatibility rules.

## Octave source

- Indent two spaces and use explicit terminators such as `endif`,
  `endfor` and `endfunction`.
- Put a space before function-call parentheses and after argument commas:
  `value = max (abs (signal), limit);`. Indexing has no space before its
  parentheses: `states{id}` and `rates(id, 2)`. Within matrix and cell
  constructors, keep call parentheses adjacent to the function name to
  avoid changing how Octave parses the expression.
- Space binary operators for readability. Compact expressions such as
  `1:end-1` and simple indexing such as `rates(:,2)` are valid exceptions.
  A style checker must distinguish indexing from function calls.
- Prefer double-quoted strings in new code, as GNU Octave does. Single
  quotes are appropriate for literal backslashes, regular expressions and
  C templates containing many double quotes. Converting quotes requires
  checking escape semantics; do not apply a blanket replacement. MATLAB
  reference producers retain syntax supported by MATLAB.
- Use `!` for negation and `!=` for inequality. Use `~` for an intentionally
  ignored output, with commas between output arguments. Check that the
  callee does not depend on `isargout` before replacing a dummy output.
- Split branches with several mutations onto separate lines. A short
  guard or single assignment may stay on one line. Choose line breaks by
  readability rather than a fixed function or line-length limit.
- Use lowercase names with underscores. Name compiler and scheduling
  locals by their role, such as `child_inports` or `next_hits`. Standard
  signal names such as `u`, `x` and `y` remain useful in numerical formulas.
  Do not rename public functions, model fields or C symbols for style.
- Use `##` for standalone comments and `#` for inline comments in
  Octave-only code. Use `%` in MATLAB-compatible files. Do not mix comment
  delimiters within a file; retain Texinfo help and `%!` test directives.

## Structure and generated C

Keep a helper used by one public function in that function's file. Shared
implementation belongs in `inst/private/`. Extract a helper when its
inputs, outputs and responsibility are clear. Preserve graphics-cache
ownership, callback order, clock commits and event-localization order.
Avoid broad scheduler rewrites in a formatting change.

Generated C is reviewed source. Separate argument checks, state mutations
and returns; space logical and arithmetic operators and wrap long guard
conditions. Retain C99 compatibility and the documented exported API.
Verify emitter changes by compiling and comparing supported models, not
by checking the appearance of the template alone.

## UI, errors and documentation

Use consistent title capitalization for editor buttons and dialog titles,
and sentence capitalization for prompts and explanations. Alerts should
say what happened and offer a relevant next action. Preserve the spelling
of block types and parameter names.

Keep documented error and warning identifiers stable. Include the block
or port and a remedy when that information is available; internal helpers
can intentionally report through a public API's identifier namespace.

Every installed public function needs reachable help immediately after
its declaration, with usage, arguments, results and an example. Use
Texinfo `@code` and `@var` in help, and backticks for code elements in
Markdown. Explain unfamiliar domain abbreviations on first use; prefer
plain phrases such as "for example" where they read naturally. Historical
reviews and quoted references should retain their original wording.

## Verification

Use the existing `test_ob_docs`, `test_ob_package_layout` and
`test_ob_help_text` checks for documentation and package contracts.
Run runtime, compiled-C and Qt checks appropriate to the files changed;
see [tests/README.md](../tests/README.md). A regular-expression-only style
checker must not reject valid indexing, escaped strings or reference code.
