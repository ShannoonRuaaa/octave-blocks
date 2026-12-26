function text = ob_c_apply_prefix (text, prefix)
  % Rewrite generated ob_ / OB_ C identifiers to use a custom symbol prefix
  % so multiple separately compiled models can link into one executable
  % without symbol collisions. Comments, string/char literals, preprocessor
  % includes, and standalone runner macros (OB_STANDALONE, OB_LOG_STRIDE,
  % OB_LOG_BLOCK) are preserved untouched.
  if (strcmp (prefix, 'ob_')), return; endif
  if (! ischar (prefix) || rows (prefix) != 1 || isempty (regexp (prefix, '^[A-Za-z][A-Za-z0-9_]*_$', 'once')))
    error ('ob_codegen:InvalidOption', ...
           'ob_codegen: symbol_prefix must match ^[A-Za-z][A-Za-z0-9_]*_$ (e.g. ''plant_'')');
  endif
  % Skip non-code spans in the same PCRE scan as the prefixes. Rebuilding
  % once avoids rescanning suffixes or matching a prefix we just emitted.
  skip = ['(?m:^[ \t]*#[ \t]*(?:include|error)\>[^\n]*)|' ...
          '/\*.*?\*/|//[^\n]*|"(?:[^"\\]++|\\.)*"|''(?:[^''\\]++|\\.)*'''];
  pattern = ['(?:' skip ')(*SKIP)(*F)|' ...
             '\<(?:ob_|OB_(?!(?:STANDALONE|LOG_STRIDE|LOG_BLOCK)\>))'];
  [hits, parts] = regexp (text, pattern, 'match', 'split', 'dotall');
  if (isempty (hits)), return; endif
  chunks = cell (1, 2 * numel (hits) + 1);
  chunks(1:2:end) = parts;
  replacements = {prefix, upper(prefix)};
  chunks(2:2:end) = replacements(1 + strcmp (hits, 'OB_'));
  text = [chunks{:}];
endfunction
