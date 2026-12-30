**The window list goes on while macOS holds a thumbnail (2026-12-30, branch `thumbnail-answer` from main at 68619031d).**
Found by reading (the night's hunt, bug-mac-windows 7) and then seen in a log. The catalog looks for new and closed windows every 2 s, and
takes the thumbnails in the same loop. A look is waited for 5 s at most; a thumbnail was waited for without an end.

The log (Noah's Mac, 2026-12-25, 02:46:51 to 02:47:43): macOS's capture service answered no start for up to 54 s. In that time a
device connected three times, at which every thumbnail is due, and not one was sent; looks at the windows were
answered all the while (the Desktop's second try at 02:47:19 says one was, and none said it was not). The first thumbnail went out in the second in which the held starts were answered. So the
loop stood in a thumbnail, and with it the news of windows opened and closed, the menus and what follows the displays. Issue #706
has the same service held for over six minutes. (A pick looks at the windows by itself, so it still worked.)

Now a thumbnail is waited for 5 s (`AnswerWithin`, as every start, stop and look), then no other is asked for 30 s unless it
answers; the looks go on. A window whose thumbnail did not come is taken again first. The log says both, and `thumb.unanswered` counts them.

Verified: `catalog-look`, with the loop in virtual time over a service held for 52 s and for 372 s: longest without a look 7 s, before
the whole hang. Not verified: a real hang, which no agent can cause.
