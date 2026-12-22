function enabled = ob_r2026b ()
  % Share the command API compatibility setting with its library builders.
  enabled = isequal (getappdata (0, '__octave_blocks_r2026b__'), true);
endfunction
