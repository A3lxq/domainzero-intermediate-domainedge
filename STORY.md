# Case File 3: Domain Edge

The helpdesk credential doesn't open a workstation this time — it
opens onto Meridian's actual domain. Case File 3 is the real Active
Directory Domain Controller, not a stand-in, and it's reachable the
moment you know the domain exists.

The same "Reception" share from Case File 1 is still leaking: an
employee list, and an IT policy document that — without meaning to —
describes exactly what pattern Meridian's passwords follow. A short
spray against the real domain, using that pattern, lands a working
account.

It's a low-privilege one. But low-privilege is still a domain account,
and a domain account can read what Meridian's own default permissions
leave open: Administrator's own description field, sitting there for
anyone authenticated to see. Case File 3 closes on a detail that reads
like a note someone else already left.
