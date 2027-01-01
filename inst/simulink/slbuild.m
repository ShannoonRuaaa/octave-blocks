function info = slbuild (sys, varargin)
  % SLBUILD  Pre-compile the C99 accelerated simulation target for a model.
  %   info = slbuild (SYS)
  %
  % Compile the loaded model SYS as it is now, including unsaved changes,
  % and run one step of the result. A later sim call in accelerator mode
  % can then reuse the build. A model outside the C subset, a missing
  % compiler or a failed compilation raises the error of ob_accelerate.
  %
  % INFO has the fields ModelName, Checksum (the checksum from
  % Simulink.BlockDiagram.getChecksum), Accelerated (true), BuildTime
  % (seconds) and Note (why the slower compiler path was used, else '').
  info = ob_simulink ('slbuild', sys, varargin{:});
endfunction
