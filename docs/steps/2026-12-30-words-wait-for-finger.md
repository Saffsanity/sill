**While Swipe to Type gets its words ready, a finger that moves the pointer no longer waits for it (2026-12-30, branch `words-wait-for-finger` from main at 6861903).**
With Swipe to Type or Word Suggestions on, a device asks iOS's spelling checker 5,564 questions, once ever, a few minutes in all. Each holds the main thread: 3.7 to 7.7 ms
on a Mac, up to four times that reckoned for an iPhone (docs/steps/2026-12-27-swipe-typing.md). The questions waited for a key on Sill's keyboard and
not for a finger on the trackpad or the picture, whose next move then came one to four refreshes late.

Now they wait for anything the person's hand sends the Mac (`StreamClient.lastPersonInputAt` tells `SwipeHuntPace.handAt`), as they do for a key: 0.15 s after
the last one, and after a second of it one question goes in between, so they always get done. In the check's model, a finger that moves the pointer for 30 s with
questions of 15 ms: 27 of them, 667 before.

The price: with a finger on the pointer all the time the words come later, as they already did for somebody who types all the time.
Off unless turned on, and nothing at all once the words are there but one number kept at each input. Battery: the same questions, spread out.

Found on the way, not changed: this check's two cases of the Debug build's recorder fail on a Mac whose screen is locked (the file asks for complete
protection), on main too; on GitHub's they pass.
