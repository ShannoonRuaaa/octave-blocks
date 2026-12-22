function value = ob_simulink_sum (a, b)
  % Equal-width integer inputs wrap by default in a Simulink Sum.
  % Through 32 bits the entire sum and the modulus are exact in double.
  kind = class (a);
  if (! isa (b, kind) || any (strcmp (kind, {'int64', 'uint64'})))
    value = a + b;
    return;
  endif
  lo = double (intmin (kind)); hi = double (intmax (kind));
  value = cast (mod (double (a) + double (b) - lo, hi - lo + 1) + lo, kind);
endfunction
