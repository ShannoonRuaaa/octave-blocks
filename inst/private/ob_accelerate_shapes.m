function shapes = ob_accelerate_shapes (statics, ids, t)
  % Output shapes of the user Functions of an accelerated build.
  %
  %   shapes = ob_accelerate_shapes (statics, ids, t)
  %
  % statics  ob_accelerate_statics of the model (an initialized context)
  % ids      flat ids of the Function blocks without a C mapping (plan.ids)
  % t        output times (t(1) names the time in the error message)
  %
  % shapes is the struct array (id, shape) that ob_codegen takes as
  % external_shapes: each block's value at t(1) in the initialized context
  % (the C hook checks every later call against it).  A value that is not
  % a real full double matrix with two dimensions raises
  % octave_blocks:accelerate_unsupported.  Shared by accelerate = true and
  % accelerate = 'engine' (the same check, order and text).
  shapes = struct ('id', {}, 'shape', {});
  for id = ids
    value = statics.current{id};
    if (! isa (value, 'double') || ! isreal (value) || issparse (value) || ndims (value) != 2)
      unsupported (['Function ''%s'' returned a %s value at t = %.17g; accelerated builds ' ...
                    'need real double matrices'], statics.model.blocks(id).name, ...
                   value_class (value), t(1));
    endif
    shapes(end+1) = struct ('id', id, 'shape', size (value));
  endfor
endfunction

function text = value_class (value)
  text = class (value);
  if (isnumeric (value) && ! isreal (value)), text = ['complex ' text]; endif
  if (issparse (value)), text = ['sparse ' text]; endif
  if (ndims (value) > 2), text = sprintf ('%d-D %s', ndims (value), text); endif
endfunction

function unsupported (varargin)
  error ('octave_blocks:accelerate_unsupported', '%s', ...
         ['ob_accelerate: model is outside the accelerated C subset: ' sprintf(varargin{:})]);
endfunction
