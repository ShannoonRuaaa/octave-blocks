function vars = findVars (sys, varargin)
  % Simulink.findVars  Find referenced workspace variables in a model.
  if (! isempty (varargin))
    error ('octave_blocks:InvalidInput', 'findVars supports only a loaded model');
  endif
  blks = find_system (sys, 'Type', 'block');
  found = struct ();
  for i = 1:numel (blks)
    b = blks{i};
    pnames = {'Gain', 'Value', 'InitialCondition', 'Numerator', 'Denominator', 'UpperLimit', 'LowerLimit'};
    for k = 1:numel (pnames)
      try
        val = get_param (b, pnames{k});
      catch
        continue;
      end
      if (~ischar (val) || isempty (val))
        continue;
      end
      toks = regexp (val, '(?<![.A-Za-z0-9_])[A-Za-z_][A-Za-z0-9_]*', 'match');
      for j = 1:numel (toks)
        nm = toks{j};
        if (ismember (nm, {'pi', 'inf', 'Inf', 'nan', 'NaN', 'true', 'false', 'eps'}))
          continue;
        end
        if (evalin ('base', sprintf ('exist(''%s'', ''var'')', nm)) == 1)
          if (~isfield (found, nm))
            found.(nm) = {b};
          elseif (~any (strcmp (found.(nm), b)))
            found.(nm){end + 1} = b;
          end
        end
      end
    end
  end
  names = fieldnames (found);
  vars = repmat (struct ('Name', '', 'Source', 'base workspace', ...
                         'SourceType', 'base workspace', 'Users', {{}}), ...
                 numel (names), 1);
  for i = 1:numel (names)
    vars(i).Name = names{i};
    vars(i).Users = found.(names{i});
  end
endfunction
