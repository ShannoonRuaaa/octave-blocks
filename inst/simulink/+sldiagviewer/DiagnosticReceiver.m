function rec = DiagnosticReceiver ()
  % DIAGNOSTICRECEIVER  Return a snapshot/accessor struct of recorded sldiagviewer entries.
  rec = struct ('getEntries', @() getfield (sldiagviewer.diag_log ('get'), 'entries'), ...
                'clear', @() sldiagviewer.diag_log ('clear'));
endfunction
