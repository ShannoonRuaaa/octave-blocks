function sig_obj = getSignal (sig_id)
  % GETSIGNAL  Return a Simulink.sdi.Signal object for sig_id.
  db = Simulink.sdi.sdi_store ('get_db');
  pos = find ([db.signals.ID] == sig_id, 1);
  if (isempty (pos))
    error ('ob_simulink:NotFound', 'Simulink.sdi.getSignal: Signal ID %d not found', sig_id);
  endif
  sig_obj = Simulink.sdi.Signal (db.signals(pos));
endfunction
