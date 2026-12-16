function translation = ob_function_translate (name, file, text)
  % Translate a one-line user Function file to a C expression, if it can.
  %
  %   translation = ob_function_translate (name, file, text)
  %
  % name is the Function block's function name, file the user .m file it
  % resolves to (ob_function_source) and text that file's contents.  The
  % result has fields ok, reason (why not, when ok is false), expression
  % (the C expression of the output, reading the inputs as ob_in[0],
  % ob_in[1], ...) and inputs (the number of declared inputs).  Used by
  % ob_accelerate when translate_functions is on; anything outside the
  % subset below is not an error: the block keeps calling Octave.
  %
  % Subset: a function file whose only code is the header with one output
  % and at least one named input, one assignment 'OUT = EXPR;' and an
  % optional end/endfunction (comments, block comments and blank lines are
  % allowed).  EXPR uses decimal numeric literals (no imaginary, hex or
  % binary forms), the input names, binary + - * / .* ./ ^ .^, unary - and
  % +, parentheses and calls of the builtins ob_c_function maps to C with
  % matching arity.  Inputs and output must be scalars (ob_codegen checks
  % the compiled shapes), so matrix and element operators are equivalent.
  % Octave's precedence and associativity (oct-parse.yy) are followed:
  % + - below * / .* ./, below unary - +, below ^ .^; all binary operators
  % are left-associative, so -2^2 is -(2^2), 2^3^2 is (2^3)^2 and 2^-1 is
  % 2^(-1).  A signed exponent followed by another power (2^-1^2) is
  % refused.  The C text is fully parenthesized in Octave's evaluation
  % order and literals round-trip with %.17g.
  %
  % NaN and domain errors: where Octave's result would be complex (sqrt,
  % log or log10 of a negative number, asin or acos outside [-1, 1], a
  % negative base to a non-integer power), C gives NaN.  ob_codegen calls
  % the Octave function instead for any evaluation whose C value is NaN or
  % Inf, so the expression must never turn a NaN into a finite value:
  % powers (^, .^, power), two-argument min and max and hypot are emitted as
  % the export's helpers ob_tr_pow, ob_tr_min, ob_tr_max and ob_tr_hypot
  % (ob_codegen), which return NaN for any NaN operand (ob_tr_pow also for a
  % negative base with an exponent that Octave does not treat as an
  % integer); every other operation of the subset propagates NaN in C.  For
  % other operands they equal pow, Octave's min and max (a tie gives the
  % first operand, as in Octave) and hypot.
  %
  % Successful parses are cached by name and text; whether each called
  % builtin is still the unshadowed builtin (on the path, as a command-line
  % function, in a private folder next to the file, or as a @double method)
  % is checked again on every call.  This function never raises an error.
  %
  % For generated Octave runs (ob_octave_codegen) the result also has
  % octave (the expression's own tokens joined by spaces, input K written
  % @K@: with inputs substituted, Octave reads it as the same operations in
  % the same order, since the subset has no transpose, brackets or command
  % syntax), calls (the number of builtin calls) and integer_powers (true
  % when every ^ and .^ has a decimal literal exponent with an integer
  % value of magnitude below 2^31 - 1, possibly signed, so that real inputs
  % give a real result: Octave's power gives a complex result for a
  % negative base when the exponent is not an integer inside the int
  % range).
  translation = struct ('ok', false, 'reason', '', 'expression', '', 'inputs', 0, ...
                        'octave', '', 'calls', 0, 'integer_powers', false);
  persistent parses
  if (isempty (parses)), parses = containers.Map (); endif
  if (! ischar (name) || ! ischar (file) || ! ischar (text) || rows (name) != 1 ...
      || rows (file) != 1 || isempty (file) || ! isvarname (name))
    translation.reason = 'not a user .m file';
    return;
  endif
  [unused, base] = fileparts (file);
  if (! strcmp (base, name))
    translation.reason = 'not a function file (the file name differs from the function name)';
    return;
  endif
  key = hash ('sha1', [name char(0) text]);
  if (isKey (parses, key))
    parsed = parses(key);
  else
    [parsed, reason] = parse_file (name, text);
    if (! isempty (reason))
      translation.reason = reason;
      return;
    endif
    if (parses.Count >= 256), parses = containers.Map (); endif
    parses(key) = parsed;
  endif
  reason = check_calls (parsed.calls, file);
  if (! isempty (reason))
    translation.reason = reason;
    return;
  endif
  translation = struct ('ok', true, 'reason', '', 'expression', parsed.expression, ...
                        'inputs', parsed.inputs, 'octave', parsed.octave, ...
                        'calls', rows (parsed.calls), 'integer_powers', parsed.integer_powers);
endfunction

function [parsed, reason] = parse_file (name, text)
  parsed = struct ('expression', '', 'inputs', 0, 'calls', {cell(0, 2)}, 'octave', '', ...
                   'integer_powers', false);
  reason = '';
  % Code lines without comments.
  lines = strsplit (strrep (text, "\r", ''), "\n");
  code = {};
  depth = 0;
  for k = 1:numel (lines)
    line = lines{k};
    trimmed = strtrim (line);
    if (any (strcmp (trimmed, {'%{', '#{'})))
      depth += 1;
      continue;
    endif
    if (depth > 0)
      if (any (strcmp (trimmed, {'%}', '#}'}))), depth -= 1; endif
      continue;
    endif
    cut = find (line == '%' | line == '#', 1);
    if (! isempty (cut)), line = line(1:cut-1); endif
    if (! isempty (strtrim (line))), code{end+1} = line; endif
  endfor
  if (depth > 0)
    reason = 'not a function file (unterminated block comment)';
    return;
  endif
  for k = 1:numel (code)
    if (any (code{k} == '''' | code{k} == '"'))
      reason = 'string or transpose';
      return;
    elseif (! isempty (strfind (code{k}, '...')))
      reason = 'continuation (...)';
      return;
    elseif (any (code{k} == '\'))
      reason = 'token ''\'' (left division or continuation)';
      return;
    endif
  endfor
  if (isempty (code) || isempty (regexp (code{1}, '^\s*function\>', 'once')))
    reason = 'not a function file';
    return;
  endif
  if (numel (code) >= 3 && ! isempty (regexp (code{end}, '^\s*(end|endfunction)\s*[;,]?\s*$', 'once')))
    code(end) = [];
  endif
  for k = 2:numel (code)
    if (! isempty (regexp (code{k}, '^\s*function\>', 'once')))
      reason = 'subfunction';
      return;
    endif
  endfor
  if (numel (code) != 2)
    reason = 'statement count (exactly one assignment is translated)';
    return;
  endif
  % Header: one output, named inputs.
  header = regexp (code{1}, '^\s*function\s+(\[\s*\w+\s*\]|\w+)\s*=\s*(\w+)\s*\(([^)]*)\)\s*$', ...
                   'tokens', 'once');
  if (isempty (header))
    reason = 'unsupported function header (one output and named inputs are needed)';
    return;
  endif
  output = regexprep (header{1}, '[\[\]\s]', '');
  if (! strcmp (header{2}, name))
    reason = 'not a function file (the header names another function)';
    return;
  endif
  if (! isvarname (output) || strcmp (output, 'varargout'))
    reason = 'unsupported output';
    return;
  endif
  if (isempty (strtrim (header{3})))
    reason = 'inputs (at least one named input is needed)';
    return;
  endif
  inputs = strtrim (strsplit (header{3}, ','));
  for k = 1:numel (inputs)
    if (! isvarname (inputs{k}) || strcmp (inputs{k}, 'varargin') ...
        || any (strcmp (inputs(1:k-1), inputs{k})))
      reason = 'inputs (only distinct plain names are translated)';
      return;
    endif
  endfor
  % The statement: OUT = EXPR;
  statement = regexp (code{2}, '^\s*(\w+)\s*=\s*(.*?)\s*;\s*$', 'tokens', 'once');
  if (isempty (statement))
    if (isempty (regexp (code{2}, ';\s*$', 'once')))
      reason = 'semicolon (the statement must end with one)';
    else
      reason = 'statement (not a single assignment)';
    endif
    return;
  endif
  if (! strcmp (statement{1}, output))
    reason = 'statement (it does not assign the output)';
    return;
  endif
  [tokens, reason] = tokenize (statement{2});
  if (! isempty (reason)), return; endif
  s = struct ('kinds', {tokens.kinds}, 'texts', {tokens.texts}, 'values', tokens.values, ...
              'inputs', {inputs}, 'name', name);
  [expression, p, calls, reason] = parse_expression (s, 1, 0);
  if (! isempty (reason)), return; endif
  if (p <= numel (s.kinds))
    reason = sprintf ('token ''%s'' after the expression', s.texts{p});
    return;
  endif
  if (numel (expression) > 8192)
    reason = 'too complex (the C expression is too long)';
    return;
  endif
  [octave, integer_powers] = octave_text (s);
  parsed = struct ('expression', expression, 'inputs', numel (inputs), 'calls', {calls}, ...
                   'octave', octave, 'integer_powers', integer_powers);
endfunction

function [text, integer_powers] = octave_text (s)
  % The parsed expression as Octave text: its tokens, unchanged, joined by
  % spaces (outside brackets whitespace never changes how Octave reads
  % them), with input K written @K@.  INTEGER_POWERS: the operand of every
  % power operator is a number token with an integer value after optional
  % unary signs (an exponent is a primary or a signed operand, so that
  % number is the whole exponent) and a magnitude below 2^31 - 1: Octave's
  % power takes an exponent as an integer only strictly between INT_MIN and
  % INT_MAX (xisint), and gives a negative base and any other exponent a
  % complex result.
  parts = s.texts;
  for p = 1:numel (parts)
    if (strcmp (s.kinds{p}, 'name'))
      k = find (strcmp (s.inputs, parts{p}), 1);
      if (! isempty (k)), parts{p} = sprintf ('@%d@', k); endif
    endif
  endfor
  text = strjoin (parts, ' ');
  integer_powers = true;
  for p = find (strcmp (s.texts, '^') | strcmp (s.texts, '.^'))
    q = p + 1;
    while (q <= numel (s.kinds) && strcmp (s.kinds{q}, 'op') && any (strcmp (s.texts{q}, {'+', '-'})))
      q += 1;
    endwhile
    if (q > numel (s.kinds) || ! strcmp (s.kinds{q}, 'number') || s.values(q) != fix (s.values(q)) ...
        || ! (abs (s.values(q)) < 2147483647))
      integer_powers = false;
    endif
  endfor
endfunction

function [tokens, reason] = tokenize (text)
  % Octave's lexing rules, restricted to the subset.
  tokens = struct ('kinds', {{}}, 'texts', {{}}, 'values', zeros (1, 0));
  reason = '';
  letters = ['A':'Z' 'a':'z'];
  digits = '0':'9';
  p = 1; n = numel (text);
  while (p <= n)
    c = text(p);
    if (c == ' ' || c == "\t")
      p += 1;
      continue;
    endif
    if (numel (tokens.kinds) >= 512)
      reason = 'too complex (more than 512 tokens)';
      return;
    endif
    rest = text(p:end);
    if (any (c == digits) || (c == '.' && p < n && any (text(p+1) == digits)))
      m = regexp (rest, '^(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?', 'match', 'once');
      q = p + numel (m);
      % '2.^x' is 2 .^ x and '2./x' is 2 ./ x: Octave leaves the dot to
      % the operator.
      if (m(end) == '.' && q <= n && any (text(q) == '*/^\'''))
        m(end) = [];
        q -= 1;
      endif
      if (q <= n)
        d = text(q);
        if (any (d == letters) || any (d == digits) || d == '_')
          reason = sprintf ('number with suffix ''%s'' (imaginary, hex, binary or d exponent)', d);
          return;
        endif
        if (d == '.' && (m(end) == '.' || q == n || ! any (text(q+1) == '*/^')))
          reason = 'number followed by a dot';
          return;
        endif
      endif
      value = str2double (m);
      if (! isfinite (value) || ! isreal (value))
        reason = sprintf ('number %s is not finite', m);
        return;
      endif
      tokens = push (tokens, 'number', m, value);
      p = q;
    elseif (any (c == letters))
      m = regexp (rest, '^[A-Za-z]\w*', 'match', 'once');
      if (iskeyword (m))
        reason = sprintf ('unsupported name ''%s'' (keyword)', m);
        return;
      endif
      tokens = push (tokens, 'name', m, NaN);
      p += numel (m);
    else
      two = '';
      if (p < n), two = text(p:p+1); endif
      if (any (strcmp (two, {'.*', './', '.^'})))
        tokens = push (tokens, 'op', two, NaN);
        p += 2;
      elseif (any (strcmp (two, {'++', '--'})))
        reason = sprintf ('token ''%s'' (increment or decrement)', two);
        return;
      elseif (any (c == '+-*/^(),'))
        tokens = push (tokens, 'op', c, NaN);
        p += 1;
      else
        reason = sprintf ('token ''%s''', c);
        return;
      endif
    endif
  endwhile
endfunction

function tokens = push (tokens, kind, text, value)
  tokens.kinds{end+1} = kind;
  tokens.texts{end+1} = text;
  tokens.values(end+1) = value;
endfunction

function yes = is_op (s, p, list)
  yes = p <= numel (s.kinds) && strcmp (s.kinds{p}, 'op') && any (strcmp (s.texts{p}, list));
endfunction

function [c, p, calls, reason] = parse_expression (s, p, depth)
  % expression := term (('+' | '-') term)*, left-associative.
  [c, p, calls, reason] = parse_term (s, p, depth);
  while (isempty (reason) && is_op (s, p, {'+', '-'}))
    op = s.texts{p};
    [right, p, more, reason] = parse_term (s, p + 1, depth);
    if (isempty (reason))
      c = ['(' c ' ' op ' ' right ')'];
      calls = [calls; more];
    endif
  endwhile
endfunction

function [c, p, calls, reason] = parse_term (s, p, depth)
  % term := unary (('*' | '/' | '.*' | './') unary)*, left-associative.
  [c, p, calls, reason] = parse_unary (s, p, depth);
  while (isempty (reason) && is_op (s, p, {'*', '/', '.*', './'}))
    op = strrep (s.texts{p}, '.', '');
    [right, p, more, reason] = parse_unary (s, p + 1, depth);
    if (isempty (reason))
      c = ['(' c ' ' op ' ' right ')'];
      calls = [calls; more];
    endif
  endwhile
endfunction

function [c, p, calls, reason] = parse_unary (s, p, depth)
  % unary := ('+' | '-') unary | power: unary minus binds looser than the
  % power operators (-2^2 is -4) and tighter than * and /.
  if (depth > 32)
    c = ''; calls = cell (0, 2); reason = 'too complex (nesting)';
    return;
  endif
  if (is_op (s, p, {'+', '-'}))
    op = s.texts{p};
    [c, p, calls, reason] = parse_unary (s, p + 1, depth + 1);
    if (isempty (reason) && op == '-'), c = ['(-' c ')']; endif
    return;
  endif
  [c, p, calls, reason] = parse_power (s, p, depth);
endfunction

function [c, p, calls, reason] = parse_power (s, p, depth)
  % power := primary (('^' | '.^') operand)*, left-associative (2^3^2 is
  % (2^3)^2).
  [c, p, calls, reason] = parse_primary (s, p, depth);
  while (isempty (reason) && is_op (s, p, {'^', '.^'}))
    [right, p, more, reason, signed] = parse_operand (s, p + 1, depth);
    if (! isempty (reason)), return; endif
    if (signed && is_op (s, p, {'^', '.^'}))
      reason = 'signed exponent followed by another power';
      return;
    endif
    c = ['ob_tr_pow(' c ', ' right ')'];
    calls = [calls; more];
  endwhile
endfunction

function [c, p, calls, reason, signed] = parse_operand (s, p, depth)
  % operand := ('+' | '-') operand | primary (2^-1 is 2^(-1)).
  signed = false;
  if (depth > 32)
    c = ''; calls = cell (0, 2); reason = 'too complex (nesting)';
    return;
  endif
  if (is_op (s, p, {'+', '-'}))
    op = s.texts{p};
    [c, p, calls, reason] = parse_operand (s, p + 1, depth + 1);
    signed = true;
    if (isempty (reason) && op == '-'), c = ['(-' c ')']; endif
    return;
  endif
  [c, p, calls, reason] = parse_primary (s, p, depth);
endfunction

function [c, p, calls, reason] = parse_primary (s, p, depth)
  % primary := number | input | builtin '(' expression (',' expression)* ')'
  %          | '(' expression ')'
  c = ''; calls = cell (0, 2); reason = '';
  if (depth > 32)
    reason = 'too complex (nesting)';
    return;
  endif
  if (p > numel (s.kinds))
    reason = 'token (the expression ends early)';
    return;
  endif
  text = s.texts{p};
  switch (s.kinds{p})
    case 'number'
      c = ob_c_number_list (s.values(p));
      p += 1;
    case 'name'
      k = find (strcmp (s.inputs, text), 1);
      if (! isempty (k))
        if (is_op (s, p + 1, {'('}))
          reason = sprintf ('indexing of input ''%s''', text);
          return;
        endif
        c = sprintf ('ob_in[%d]', k - 1);
        p += 1;
        return;
      endif
      if (! is_op (s, p + 1, {'('}))
        reason = sprintf ('unsupported name ''%s'' (not an input)', text);
        return;
      endif
      p += 2;
      operands = {};
      while (true)
        [argument, p, more, reason] = parse_expression (s, p, depth + 1);
        if (! isempty (reason)), return; endif
        operands{end+1} = argument;
        calls = [calls; more];
        if (is_op (s, p, {','}))
          p += 1;
        elseif (is_op (s, p, {')'}))
          p += 1;
          break;
        else
          reason = 'token (a call needs , or ))';
          return;
        endif
      endwhile
      count = numel (operands);
      if (strcmp (text, s.name))
        reason = sprintf ('unsupported function ''%s'' (recursion)', text);
        return;
      endif
      try
        [template, arity] = ob_c_function (text, count);
      catch err
        if (! isempty (strfind (err.message, 'shadowed')))
          reason = sprintf ('builtin %s is shadowed or is not the supported builtin', text);
        else
          reason = sprintf ('unsupported function ''%s''', text);
        endif
        return;
      end_try_catch
      if (arity != count || isempty (template))
        reason = sprintf ('unsupported function ''%s'' with %d arguments', text, count);
        return;
      endif
      % NaN-propagating helpers (see the help above) instead of the C
      % templates, which may turn a NaN operand into a finite value.
      helpers = struct ('power', 'ob_tr_pow', 'min', 'ob_tr_min', 'max', 'ob_tr_max', ...
                        'hypot', 'ob_tr_hypot');
      if (count == 2 && isfield (helpers, text))
        c = [helpers.(text) '(' operands{1} ', ' operands{2} ')'];
      else
        c = strrep (template, 'INPUT_A', operands{1});
        if (count > 1), c = strrep (c, 'INPUT_B', operands{2}); endif
      endif
      calls = [calls; {text, count}];
    otherwise
      if (strcmp (text, '('))
        [c, p, calls, reason] = parse_expression (s, p + 1, depth + 1);
        if (! isempty (reason)), return; endif
        if (! is_op (s, p, {')'}))
          reason = 'token (missing ))';
          return;
        endif
        p += 1;
      else
        reason = sprintf ('token ''%s'' where a value is expected', text);
      endif
  endswitch
endfunction

function reason = check_calls (calls, file)
  % Every called builtin must still be the builtin that this file would
  % call: not shadowed on the path (ob_c_function), by a command-line
  % function (exist then reports 103 instead of 5), by a private function
  % next to the file, or by a @double method of any method file type.
  reason = '';
  methods = {'.m', '.oct', '.mex', '.p', ['.' mexext()]};
  if (isempty (calls)), return; endif
  beside = fullfile (fileparts (file), 'private');
  local = exist (beside, 'dir') == 7;
  [unused, first] = unique (strcat (calls(:, 1), '/', cellfun (@num2str, calls(:, 2), 'uniformoutput', false)));
  for k = reshape (first, 1, [])
    f = calls{k, 1};
    try
      ob_c_function (f, calls{k, 2});
    catch
      reason = sprintf ('builtin %s is shadowed or is not the supported builtin', f);
      return;
    end_try_catch
    if (exist (f) != 5)
      reason = sprintf ('builtin %s is shadowed (for example by a command-line function)', f);
      return;
    endif
    if (local && ! isempty (dir (fullfile (beside, [f '.*']))))
      reason = sprintf ('builtin %s is shadowed by a private function next to the file', f);
      return;
    endif
    for extension = methods
      if (! isempty (file_in_loadpath (['@double/' f extension{1}])))
        reason = sprintf ('builtin %s is shadowed by a @double method', f);
        return;
      endif
    endfor
  endfor
endfunction
