function model = ob_moving_average (window = 4, Ts = 0.1, x0 = 0, offset = 0, frame_size = [])
% OB_MOVING_AVERAGE  Average the last WINDOW samples of each input element.
%   model = ob_moving_average (window, Ts, x0, offset, frame_size)
%
%   WINDOW is a positive integer.  Missing samples are filled with x0
%   (default zero), so a four-sample window driven by 4 gives 1, 2, 3, 4.
%   Timing and signal dimensions follow ob_discrete_fir.
%
%   Example:
%     smooth = ob_moving_average (4, 0.5);

  validateattributes (window, {'numeric'}, {'scalar', 'real', 'finite', 'integer', 'positive'}, ...
                      'ob_moving_average', 'window');
  n = double (window);
  model = ob_discrete_fir (ones (1, n) / n, Ts, x0, offset, 'Dialog parameters', frame_size);
endfunction
