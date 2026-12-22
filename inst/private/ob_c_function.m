function [expression, arity] = ob_c_function (name, count = 1)
  % Map only the packaged adapters. A shadowing user function must run
  % through the host, just like a shadowed builtin below.
  if (any (strcmp (name, {'ob_simulink_sqrt', 'ob_simulink_atan2', 'ob_simulink_log', ...
                          'ob_simulink_log10', 'ob_simulink_asin', 'ob_simulink_acos', ...
                          'ob_simulink_reciprocal', 'ob_simulink_lower', 'ob_simulink_upper'})))
    root = fileparts (fileparts (mfilename ('fullpath')));
    if (! strcmp (canonicalize_file_name (which (name)), ...
                  canonicalize_file_name (fullfile (root, [name '.m']))))
      error ('ob_codegen:Unsupported', "ob_codegen: shadowed Function '%s'", name);
    endif
    arity = 1;
    operator = name(numel ('ob_simulink_')+1:end);
    switch (name)
      case 'ob_simulink_sqrt'
        expression = "(INPUT_A == 0.0 ? 0.0 : sqrt(INPUT_A))";
      case 'ob_simulink_atan2'
        arity = 2;
        expression = "(INPUT_A == 0.0 && INPUT_B == 0.0 ? 0.0 : atan2(INPUT_A, INPUT_B))";
      case 'ob_simulink_reciprocal'
        expression = "(1.0 / INPUT_A)";
      case 'ob_simulink_lower'
        arity = 2;
        expression = "(INPUT_B > INPUT_A ? INPUT_B : INPUT_A)";
      case 'ob_simulink_upper'
        arity = 2;
        expression = "(INPUT_B < INPUT_A ? INPUT_B : INPUT_A)";
      case {'ob_simulink_asin', 'ob_simulink_acos'}
        expression = [operator '(INPUT_A > 1.0 ? 1.0 : (INPUT_A < -1.0 ? -1.0 : INPUT_A))'];
      otherwise
        expression = [operator '(INPUT_A)'];
    endswitch
    return;
  endif
  unary = {"sin", "cos", "tan", "asin", "acos", "atan", "sinh", "cosh", ...
           "tanh", "exp", "log", "log10", "sqrt", "abs", "floor", "ceil", "round", ...
           "sign", "uminus"};
  binary = {"power", "atan2", "hypot", "plus", "times", "minus", "rdivide"};
  array = {"vec", "min", "max", "sum"};
  if (count == 2), binary = [binary {"min", "max"}]; endif
  if (count == 1), unary = [unary array]; endif
  if (! any (strcmp (name, [unary binary])))
    error ('ob_codegen:Unsupported', "ob_codegen: unsupported Function '%s'; arbitrary Octave functions cannot yet be exported", name);
  endif
  info = functions (str2func (name));
  if (exist (name, "builtin") != 5 || ! isempty (info.file))
    error ('ob_codegen:Unsupported', "ob_codegen: Function '%s' is shadowed or is not the supported builtin", name);
  endif
  arity = 1 + any (strcmp (name, binary));
  if (arity == 1 && any (strcmp (name, array)))
    expression = '';  % ob_c_array_function emits a whole buffer.
    return;
  endif
  switch (name)
    case "min", expression = "(INPUT_B < INPUT_A ? INPUT_B : INPUT_A)";
    case "max", expression = "(INPUT_B > INPUT_A ? INPUT_B : INPUT_A)";
    case "abs", expression = "fabs(INPUT_A)";
    case "sign", expression = "(isnan(INPUT_A) ? NAN : (double)((INPUT_A > 0.0) - (INPUT_A < 0.0)))";
    case "uminus", expression = "(-INPUT_A)";
    case "power", expression = "pow(INPUT_A, INPUT_B)";
    case "plus", expression = "(INPUT_A + INPUT_B)";
    case "minus", expression = "(INPUT_A - INPUT_B)";
    case "times", expression = "(INPUT_A * INPUT_B)";
    case "rdivide", expression = "(INPUT_A / INPUT_B)";
    otherwise
      if (arity == 1), expression = [name "(INPUT_A)"]; else expression = [name "(INPUT_A, INPUT_B)"]; endif
  endswitch
endfunction
