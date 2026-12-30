# GNOME Software

`0001-app-query-keep-dedupe-flags-a-64-bit-property.patch` applies to the
GNOME Software 51.1 source archive. It restores the property width required
by the explicitly 64-bit `GsAppListFilterFlags` enum, fixing varargs alignment
on ARMv7 without changing the public C enum ABI.

The installed 51.1-r0 package reproduces the resulting overview-page crash.
`0002-updates-page-use-the-current-refine-flags-width.patch` fixes the
Updates page's leftover 64-bit local passed to a 32-bit flags property.
Browsing to Updates reproduced this separate crash after startup was fixed.

