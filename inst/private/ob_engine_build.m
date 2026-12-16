function [code, generated, summary, meta, statics] = ob_engine_build (model, compiled, plan, options, t, scale = 1, statics = [], extra = struct ())
  % Engine program of a model, with accelerate = true's front end.
  %
  %   [code, generated, summary, meta, statics] = ob_engine_build (model, compiled, plan, options, t, scale, statics, extra)
  %
  % model     the model passed to ob_accelerate
  % compiled  struct (flat, signal_map, paths) from ob_accelerate_plan
  % plan      ob_accelerate_plan's plan
  % options   normalized solver options
  % t         output times (row)
  % scale     Transport Delay capacity scale (default 1; doubled for each
  %           rerun after OB_DELAY_OVERFLOW)
  % statics   ob_accelerate_statics of the model, or [] (default)
  % extra     more ob_engine_program build fields (tests: libm_rule)
  %
  % The steps of the per-model path (ob_accelerate's generate), in its
  % order: with user Functions (plan.ids), the initialized interpreted
  % context (statics, computed here when not given; the interpreted
  % initialization calls every user Function once at t(1)) and the check of
  % their output classes and shapes (ob_accelerate_shapes, the same text);
  % then ob_engine_program with those shapes.  Builder errors other than the
  % engine's own refusals (the shared front end, the Transport Delay size
  % limit) are worded as accelerate = true words ob_codegen's: identifier
  % octave_blocks:accelerate_unsupported, "ob_accelerate: model is outside
  % the accelerated C subset: " and the message without "ob_codegen: ".
  % The outputs are ob_engine_program's, and statics (empty when the model
  % has no user Functions and none was given).
  build = struct ('t', t, 'scale', scale);
  for name = fieldnames (extra)'
    build.(name{1}) = extra.(name{1});
  endfor
  if (! isempty (plan.ids))
    if (isempty (statics))
      statics = ob_accelerate_statics (model, t, setfield (options, 'accelerate', true));
    endif
    build.external_shapes = ob_accelerate_shapes (statics, plan.ids, t);
  endif
  try
    [code, generated, summary, meta] = ob_engine_program (model, compiled, plan, options, build);
  catch err
    if (strcmp (err.identifier, 'octave_blocks:accelerate_unsupported')), rethrow (err); endif
    error ('octave_blocks:accelerate_unsupported', '%s', ...
           ['ob_accelerate: model is outside the accelerated C subset: ' strrep(err.message, 'ob_codegen: ', '')]);
  end_try_catch
endfunction
