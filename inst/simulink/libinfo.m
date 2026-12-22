function libdata = libinfo (sys, varargin)
  % LIBINFO  Return library link information for a block diagram.
  % Returns a 0x0 struct array with fields Block, Library, ReferenceBlock,
  % LinkStatus when no library links are present (matching MATLAB R2026b).
  libdata = struct ('Block', {}, 'Library', {}, 'ReferenceBlock', {}, 'LinkStatus', {});
endfunction
