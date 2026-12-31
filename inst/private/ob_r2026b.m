function enabled = ob_r2026b ()
  % Share the command API compatibility setting with its library builders.
  data = get (0, '__appdata__');
  enabled = isfield (data, '__octave_blocks_r2026b__') && data.__octave_blocks_r2026b__;
endfunction
