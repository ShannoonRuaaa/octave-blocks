function nt = fixdt (varargin)
  % FIXDT  Construct a Simulink.NumericType object from name or numeric parameters.
  if (nargin < 1)
    error ('octave_blocks:InvalidInput', 'fixdt: at least one argument is required.');
  end

  if (nargin == 1 && (ischar (varargin{1}) || isstring (varargin{1})))
    spec = lower (strtrim (char (varargin{1})));
    switch spec
      case 'double'
        nt = Simulink.NumericType ('DataTypeMode', 'Double', 'WordLength', 64, 'FractionLength', 0);
      case 'single'
        nt = Simulink.NumericType ('DataTypeMode', 'Single', 'WordLength', 32, 'FractionLength', 0);
      case 'boolean'
        nt = Simulink.NumericType ('DataTypeMode', 'Boolean', 'WordLength', 1, 'FractionLength', 0);
      otherwise
        tok = regexp (spec, '^([su])fix(\d+)(?:_en(-?\d+))?$', 'tokens', 'once');
        if (~isempty (tok))
          if (strcmp (tok{1}, 's'))
            sgn = 'Signed';
          else
            sgn = 'Unsigned';
          end
          wl = str2double (tok{2});
          if (numel (tok) < 3 || isempty (tok{3}))
            fl = 0;
          else
            fl = str2double (tok{3});
          end
          nt = Simulink.NumericType ('DataTypeMode', 'Fixed-point: binary point scaling', ...
                                     'Signedness', sgn, 'WordLength', wl, ...
                                     'FractionLength', fl, 'Slope', 2^-fl, 'Bias', 0);
        else
          tok_i = regexp (spec, '^(u?)int(\d+)$', 'tokens', 'once');
          if (~isempty (tok_i))
            if (isempty (tok_i{1}))
              sgn = 'Signed';
            else
              sgn = 'Unsigned';
            end
            wl = str2double (tok_i{2});
            nt = Simulink.NumericType ('DataTypeMode', 'Fixed-point: binary point scaling', ...
                                       'Signedness', sgn, 'WordLength', wl, ...
                                       'FractionLength', 0, 'Slope', 1, 'Bias', 0);
          else
            error ('octave_blocks:InvalidInput', 'fixdt: unsupported type specification ''%s''.', spec);
          end
        end
    end
    validateattributes (nt.WordLength, {'numeric'}, {'scalar', 'finite', 'integer', 'positive'});
    return;
  end

  if (nargin < 2 || nargin > 4)
    error ('octave_blocks:InvalidInput', 'Expected signedness, word length and optional scaling');
  endif
  validateattributes (varargin{1}, {'numeric','logical'}, {'scalar','real','binary'});
  validateattributes (varargin{2}, {'numeric'}, {'scalar','real','finite','integer','positive'});
  if (nargin == 3)
    validateattributes (varargin{3}, {'numeric'}, {'scalar','real','finite','integer'});
  elseif (nargin == 4)
    validateattributes (varargin{3}, {'numeric'}, {'scalar','real','finite','positive'});
    validateattributes (varargin{4}, {'numeric'}, {'scalar','real','finite'});
  endif
  signed = logical (varargin{1});
  if (signed)
    sgn = 'Signed';
  else
    sgn = 'Unsigned';
  end
  wl = double (varargin{2});
  if (nargin == 2)
    nt = Simulink.NumericType ('DataTypeMode', 'Fixed-point: binary point scaling', ...
                               'Signedness', sgn, 'WordLength', wl, ...
                               'FractionLength', 0, 'Slope', 1, 'Bias', 0);
  elseif (nargin == 3)
    fl = double (varargin{3});
    nt = Simulink.NumericType ('DataTypeMode', 'Fixed-point: binary point scaling', ...
                               'Signedness', sgn, 'WordLength', wl, ...
                               'FractionLength', fl, 'Slope', 2^-fl, 'Bias', 0);
  else
    slope = double (varargin{3});
    bias = double (varargin{4});
    nt = Simulink.NumericType ('DataTypeMode', 'Fixed-point: slope and bias scaling', ...
                               'Signedness', sgn, 'WordLength', wl, ...
                               'FractionLength', -log2 (slope), 'Slope', slope, 'Bias', bias);
  end
endfunction
