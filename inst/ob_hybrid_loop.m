function model = ob_hybrid_loop (plant, controller, rates, reference = 1, initial_command = 0)
  % OB_HYBRID_LOOP  Connect a plant, sampled sensor, controller and actuator.
  %   model = ob_hybrid_loop (plant, controller, rates, reference, initial_command)
  % PLANT and CONTROLLER are single-input, single-output virtual subsystems.
  % A numeric gain can replace CONTROLLER. RATES has two [period offset]
  % rows, sensor then actuator. Internal controller clocks stay independent.
  % REFERENCE and INITIAL_COMMAND are constant column vectors. Feedback
  % starts at zero before the first sensor hit. Scopes 8, 9 and 10 show
  % the plant output, measured feedback and applied command respectively.
  % Example: m = ob_hybrid_loop (ob_rc (1, 1), 2, [.1 0; .2 0]);
  validateattributes (rates, {'numeric'}, {'real','finite','nonsparse','size',[2 2]});
  if (any (rates(:,1) <= 0 | rates(:,2) < 0 | rates(:,2) >= rates(:,1)))
    error ('octave_blocks:InvalidClock', 'Use [period offset] with 0 <= offset < period');
  endif
  validateattributes (reference, {'numeric'}, {'real','finite','nonsparse','column','nonempty'});
  validateattributes (initial_command, {'numeric'}, {'real','finite','nonsparse','column','nonempty'});
  kind = 'Subsystem';
  if (isnumeric (controller))
    validateattributes (controller, {'numeric'}, {'real','finite','nonsparse','2d','nonempty'});
    dims = [numel(initial_command), numel(reference)];
    if (! isequal (size (controller), dims) && ! (isscalar (controller) && dims(1) == dims(2)))
      error ('octave_blocks:GainShape', 'Controller gain must map reference channels to command channels');
    endif
    kind = 'Gain';
    controller = double (controller);
  endif
  model.blocks = struct ('type', {'Constant','Sum',kind,'Rate Transition', ...
                                  'Subsystem','Rate Transition','Gain','Scope','Scope','Scope'}, ...
    'value', {double(reference),[],controller,double(initial_command),plant, ...
              zeros(size(reference)),-1,[],[],[]}, ...
    'name', {'Reference','Error','Controller','Actuator','Plant','Sensor', ...
             'Negative feedback','Output','Measurement','Command'}, ...
    'x', {.08,.26,.44,.62,.80,.68,.26,.94,.88,.62}, ...
    'y', {.37,.37,.37,.37,.37,.76,.76,.37,.76,.10});
  model.edges = [1 1 2 1; 7 1 2 2; 2 1 3 1; 3 1 4 1; 4 1 5 1; ...
                 5 1 6 1; 6 1 7 1; 5 1 8 1; 6 1 9 1; 4 1 10 1];
  model.sample_times = zeros (10, 2);
  model.sample_times([6 4],:) = double (rates);
  % Reject dimension changes and instantaneous feedback before execution.
  ob_check_diagram (model);
endfunction
