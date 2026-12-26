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
  upper_prefix = upper (prefix);
  keep_upper = {'OB_STANDALONE', 'OB_LOG_STRIDE', 'OB_LOG_BLOCK'};
  n = numel (text);
  chunks = {};
  last = 1;
  i = 1;
  while (i <= n)
    ch = text(i);
    if (ch == '/' && i < n && text(i+1) == '*')
      stop = strfind (text(i+2:end), '*/');
      if (isempty (stop)), i = n + 1; else i = i + 2 + stop(1) + 1; endif
    elseif (ch == '/' && i < n && text(i+1) == '/')
      stop = find (text(i+2:end) == char (10), 1);
      if (isempty (stop)), i = n + 1; else i = i + 2 + stop; endif
    elseif (ch == '"' || ch == '''')
      quote = ch;
      i += 1;
      while (i <= n)
        if (text(i) == '\' && i < n)
          i += 2;
        elseif (text(i) == quote)
          i += 1;
          break;
        else
          i += 1;
        endif
      endwhile
    elseif (ch == '#' && (i == 1 || text(i-1) == char (10)))
      % Preserve #include and #error directives verbatim.
      stop = find (text(i+1:end) == char (10), 1);
      line_end = n;
      if (! isempty (stop)), line_end = i + stop; endif
      directive = text(i:line_end);
      if (! isempty (regexp (directive, '^#[ \t]*(include|error)\b', 'once')))
        i = line_end + 1;
      else
        i += 1;
      endif
    elseif ((ch == 'o' || ch == 'O') && i + 2 <= n && (i == 1 || ! is_ident_char (text(i-1))))
      if (strncmp (text(i:end), 'ob_', 3) || strncmp (text(i:end), 'OB_', 3))
        j = i + 3;
        while (j <= n && is_ident_char (text(j)))
          j += 1;
        endwhile
        ident = text(i:j-1);
        if (ident(1) == 'o')
          replacement = [prefix ident(4:end)];
        elseif (any (strcmp (ident, keep_upper)))
          replacement = '';
        else
          replacement = [upper_prefix ident(4:end)];
        endif
        if (! isempty (replacement))
          chunks{end+1} = text(last:i-1);
          chunks{end+1} = replacement;
          last = j;
        endif
        i = j;
      else
        i += 1;
      endif
    else
      i += 1;
    endif
  endwhile
  if (last <= n)
    chunks{end+1} = text(last:n);
  endif
  text = [chunks{:}];
endfunction

function yes = is_ident_char (ch)
  yes = (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ...
        || (ch >= '0' && ch <= '9') || ch == '_';
endfunction
