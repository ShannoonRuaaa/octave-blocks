function model = ob_moving_average (window = 4, Ts = 0.1, x0 = 0, offset = 0, frame_size = [])
% OB_MOVING_AVERAGE  Average the last WINDOW samples of each input element.
%   model = ob_moving_average (window, Ts, x0, offset, frame_size)
%
%   WINDOW is a positive integer.  Missing samples are filled with x0
%   (default zero), so a four-sample window driven by 4 gives 1, 2, 3, 4.
%   Timing and signal dimensions follow ob_discrete_fir.
%
%   Inputs (all optional):
%     window      window length, a positive integer (default 4)
%     Ts          sample period, as for ob_discrete_fir (default 0.1)
%     x0          initial history, as for ob_discrete_fir (default 0)
%     offset      sample-time offset, 0 <= offset < Ts (default 0)
%     frame_size  [] (default) or [samples channels] for frame input
%
%   Outputs:
%     model  the ob_discrete_fir (ones (1, window) / window, ...) model
%            for the value of a Subsystem block: Inport 1 is the input u,
%            Outport 1 the average y.
%
%   Example:
%     % A constant 4 gives 1, 2, 3, 4, 4 at successive half-second hits
%     m.blocks = struct ('type', {'Constant', 'Subsystem', 'Scope'}, ...
%                        'value', {4, ob_moving_average(4, 0.5), []}, ...
%                        'name', {'c', 'Average', 'y'}, ...
%                        'x', {0.1, 0.5, 0.9}, 'y', {0.5, 0.5, 0.5});
%     m.edges = [1 1 2 1; 2 1 3 1];
%     y = ob_scope_data (ob_run (m, 0:0.5:2), 3);

  validateattributes (window, {'numeric'}, {'scalar', 'real', 'finite', 'integer', 'positive'}, ...
                      'ob_moving_average', 'window');
  n = double (window);
  model = ob_discrete_fir (ones (1, n) / n, Ts, x0, offset, 'Dialog parameters', frame_size);
endfunction
