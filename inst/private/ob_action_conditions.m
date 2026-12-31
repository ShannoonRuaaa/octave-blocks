function model = ob_action_conditions (inputs, conditions, show_else, lookup = [])
% OB_ACTION_CONDITIONS  Activation signals of an If or Switch Case block.
%   MODEL = OB_ACTION_CONDITIONS (INPUTS, CONDITIONS, SHOW_ELSE, LOOKUP)
%   returns a virtual subsystem of native blocks with INPUTS numbered data
%   ports and one 0/1 output per action port. At most one output is 1.
%
%   CONDITIONS is a cell array. A text entry is an If expression of u1, u2,
%   ... in priority order; LOOKUP(NAME) evaluates any other name to a real
%   scalar. A numeric entry lists the integers of one Switch Case port,
%   compared with the first input truncated toward zero. SHOW_ELSE appends
%   the output that is 1 when no condition holds.
%
%   Inport K is block K of MODEL, which the clock resolver relies on.
%   U1(2) selects an element. The input width is not known here: such a
%   block has the field ELEMENT_INDEX, and MODEL.SCALAR_INPUTS lists the
%   inputs used without an index. ob_expand_initial_outputs resolves both.

  model = ob_builder_block ();
  for k = 1:inputs
    model = ob_builder_block (model, 'Inport', k, sprintf ('u%d', k), .05, 1 - k / (inputs + 1));
  endfor
  active = zeros (1, 0);
  earlier = [];
  model.scalar_inputs = zeros (1, 0);
  for k = 1:numel (conditions)
    if (ischar (conditions{k}))
      [model, node] = expression (model, conditions{k}, inputs, lookup);
      if (isempty (earlier))
        id = node; earlier = node;
      else
        [model, idle] = logical_block (model, 'NOT', earlier);
        [model, id] = logical_block (model, 'AND', [node idle]);
        [model, earlier] = logical_block (model, 'OR', [earlier node]);
      endif
    else
      model.scalar_inputs = 1;
      [model, id] = case_match (model, conditions{k});
      if (isempty (earlier)), earlier = id;
      else [model, earlier] = logical_block (model, 'OR', [earlier id]); endif
    endif
    active(end+1) = id;
  endfor
  if (show_else)
    if (isempty (earlier)), [model, active(end+1)] = constant (model, 1);
    else [model, active(end+1)] = logical_block (model, 'NOT', earlier); endif
  endif
  for k = 1:numel (active)
    model = ob_builder_block (model, 'Outport', k, sprintf ('Action%d', k), .95, ...
                              1 - k / (numel (active) + 1), active(k));
  endfor
endfunction

function [model, id] = case_match (model, values)
  % The truncated input equals V when it lies in a unit interval on the
  % side of V away from zero; zero itself owns the open interval (-1,1).
  id = [];
  for v = reshape (values, 1, [])
    if (v > 0), bounds = {'>=', v, '<', v + 1};
    elseif (v < 0), bounds = {'<=', v, '>', v - 1};
    else bounds = {'>', -1, '<', 1}; endif
    [model, a] = constant (model, bounds{2});
    [model, a] = compare (model, bounds{1}, 1, a);
    [model, b] = constant (model, bounds{4});
    [model, b] = compare (model, bounds{3}, 1, b);
    [model, match] = logical_block (model, 'AND', [a b]);
    if (isempty (id)), id = match;
    else [model, id] = logical_block (model, 'OR', [id match]); endif
  endfor
endfunction

function [model, id] = expression (model, text, inputs, lookup)
  % Recursive descent with the operator precedence of the M language.
  pattern = ['\s*((?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?|[A-Za-z]\w*' ...
             '|<=|>=|==|~=|&&|\|\||[-+*/<>~&|()])\s*'];
  source = regexprep (strtrim (text), ';$', '');
  [tokens, rest] = regexp (source, pattern, 'tokens', 'split');
  s = struct ('model', model, 'at', 1, 'inputs', inputs);
  s.tokens = cellfun (@(t) t{1}, tokens, 'uniformoutput', false);
  if (isempty (tokens) || ! all (cellfun (@isempty, rest))), syntax_error (text); endif
  s.text = text;
  s.lookup = lookup;
  [s, id, truth] = binary (s, 1);
  if (s.at <= numel (s.tokens)), syntax_error (text); endif
  model = s.model;
  if (! truth), [model, id] = logical_block (model, 'OR', id); endif
endfunction

function [s, id, truth] = binary (s, level)
  levels = {{'||'}, {'&&'}, {'|'}, {'&'}, {'<', '<=', '==', '~=', '>', '>='}, {'+', '-'}, {'*', '/'}};
  if (level > numel (levels))
    [s, id, truth] = unary (s);
    return;
  endif
  [s, id, truth] = binary (s, level + 1);
  while (s.at <= numel (s.tokens) && any (strcmp (s.tokens{s.at}, levels{level})))
    op = s.tokens{s.at};
    s.at += 1;
    [s, right] = binary (s, level + 1);
    truth = level <= 5;
    switch (op)
      case {'||', '|'}, [s.model, id] = logical_block (s.model, 'OR', [id right]);
      case {'&&', '&'}, [s.model, id] = logical_block (s.model, 'AND', [id right]);
      case '+', [s.model, id] = ob_builder_block (s.model, 'Sum', [], '+', .4, .5, [id right]);
      case '-'
        [s.model, right] = ob_builder_block (s.model, 'Gain', -1, 'Negate', .35, .4, right);
        [s.model, id] = ob_builder_block (s.model, 'Sum', [], '-', .4, .5, [id right]);
      case '*', [s.model, id] = ob_builder_block (s.model, 'Product', [], '*', .4, .5, [id right]);
      case '/', [s.model, id] = ob_builder_block (s.model, 'Function', [], 'rdivide', .4, .5, [id right]);
      otherwise, [s.model, id] = compare (s.model, op, id, right);
    endswitch
  endwhile
endfunction

function [s, id, truth] = unary (s)
  if (s.at > numel (s.tokens)), syntax_error (s.text); endif
  token = s.tokens{s.at};
  s.at += 1;
  truth = false;
  if (strcmp (token, '('))
    [s, id, truth] = binary (s, 1);
    s = expect (s, ')');
  elseif (strcmp (token, '~'))
    [s, id] = unary (s);
    [s.model, id] = logical_block (s.model, 'NOT', id);
    truth = true;
  elseif (strcmp (token, '-'))
    [s, id] = unary (s);
    [s.model, id] = ob_builder_block (s.model, 'Gain', -1, 'Negate', .3, .5, id);
  elseif (strcmp (token, '+'))
    [s, id] = unary (s);
  elseif (any (token(1) == '.0123456789'))
    [s.model, id] = constant (s.model, str2double (token));
  elseif (! isempty (regexp (token, '^[A-Za-z]', 'once')))
    called = s.at <= numel (s.tokens) && strcmp (s.tokens{s.at}, '(');
    port = regexp (token, '^u([1-9]\d*)$', 'tokens', 'once');
    if (! isempty (port) && str2double (port{1}) > s.inputs)
      error ('ob_simulink:InvalidParameter', 'If expression ''%s'' uses %s but the block has %d input(s)', ...
             s.text, token, s.inputs);
    elseif (called && ! isempty (port))
      [s, id] = element (s, str2double (port{1}));
    elseif (called && ! strcmp (token, 'abs'))
      error ('ob_simulink:UnsupportedFeature', ...
             'If expression ''%s'' uses %s(...); only abs and input elements such as u1(2) are supported', s.text, token);
    elseif (called)
      s.at += 1;
      [s, id] = binary (s, 1);
      s = expect (s, ')');
      [s.model, id] = ob_builder_block (s.model, 'Function', [], 'abs', .4, .5, id);
    elseif (! isempty (port))
      id = str2double (port{1});
      s.model.scalar_inputs = union (s.model.scalar_inputs, id);
    else
      value = s.lookup (token);
      if (! (isnumeric (value) || islogical (value)) || ! isscalar (value) || ! isreal (value) || ! isfinite (value))
        error ('ob_simulink:InvalidParameter', 'If expression ''%s'': %s must be a finite real scalar', s.text, token);
      endif
      [s.model, id] = constant (s.model, double (value));
    endif
  else
    syntax_error (s.text);
  endif
endfunction

function [s, id] = element (s, port)
  % One element of an input, chosen by a number or a workspace name.
  s.at += 1;
  if (s.at > numel (s.tokens)), syntax_error (s.text); endif
  token = s.tokens{s.at};
  index = str2double (token);
  if (isletter (token(1))), index = s.lookup (token);
  elseif (isnan (index)), syntax_error (s.text); endif
  if (! isnumeric (index) || ! isscalar (index) || ! isreal (index) || index < 1 || index != fix (index))
    error ('ob_simulink:InvalidParameter', 'If expression ''%s'': an input index must be a positive integer', s.text);
  endif
  s.at += 1;
  s = expect (s, ')');
  body = ob_builder_block ();
  body = ob_builder_block (body, 'Inport', 1, 'u', .1, .5);
  % Until its width is known the row fits only a column ending at INDEX.
  body = ob_builder_block (body, 'Gain', [zeros(1, index - 1) 1], 'Element', .5, .5, 1);
  body = ob_builder_block (body, 'Outport', 1, 'y', .9, .5, 2);
  body.element_index = double (index);
  [s.model, id] = ob_builder_block (s.model, 'Subsystem', body, sprintf ('u%d(%d)', port, index), .15, .5, port);
endfunction

function s = expect (s, token)
  if (s.at > numel (s.tokens) || ! strcmp (s.tokens{s.at}, token)), syntax_error (s.text); endif
  s.at += 1;
endfunction

function syntax_error (text)
  error ('ob_simulink:InvalidParameter', 'If expression ''%s'' has a syntax error', text);
endfunction

function [model, id] = constant (model, value)
  [model, id] = ob_builder_block (model, 'Constant', value, sprintf ('%.6g', value), .2, .2);
endfunction

function [model, id] = compare (model, op, left, right)
  [model, id] = ob_builder_block (model, 'Subsystem', ob_relational_operator (op), op, .5, .5, [left right]);
endfunction

function [model, id] = logical_block (model, op, sources)
  [model, id] = ob_builder_block (model, 'Subsystem', ob_logical_operator (op, numel (sources)), op, .7, .5, sources);
endfunction
