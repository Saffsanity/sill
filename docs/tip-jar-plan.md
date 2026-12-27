# The Tip Jar in Sill for iPhone and iPad

Noah, 2026-12-27: "Let's add the tip jar in before 0.8. [...] it would offer different one-time payments as well as
different monthly payments, the same that GitHub sponsors. [...] So you could also put in a custom amount for one-time or
monthly. Also, if we could add an "Are you sure" screen that displays the amount they typed in, just so that we can have
that as a required step."

And on the plan and the mockups, the same day: "I wouldn't hold 0.8 for the tip jar, but I would like to ideally have it in there
and have it switched off in the back end and enable it if it makes it in time. I wouldn't sell tips in the EU by day one. [...] I
would try the monthly tip in the first review. The amount should be $1 to $250 and [...] $1 to $100 a month. For one time, go with
B. For monthly, go with A."

Built. No switch in the code: App Store Connect turns it on and off ("On and off", below; the steps are in
docs/release-checklist.md, "Tip Jar").

## What it is

- **Where:** Settings › About and Help › Tip Jar, over Sponsors and Contributors. Never a pop-up, badge, reminder or tour card.
- **One time:** $3, $5, $10, $20, $50, $100, or Other Amount, $1 to $250. Consumables.
- **Monthly:** $1, $3, $5, $10, $20, $50, or Other Amount, $1 to $100. Auto-renewable subscriptions of one month, all in one group at one
  level, so another amount replaces the one before it.
- **A tip unlocks nothing.** Only the Tip Jar's page says a monthly tip runs, to thank for it and to change or cancel it, on
  that device alone. `Tests/checks/tip-jar` reads the sources: nothing outside the Tip Jar can ask whether someone tipped.
- **Every price is the App Store's**, in the person's own currency. The numbers above are the US prices the products are given.

## What differs from what was asked, and why

The App Store sells products at prices set beforehand: an app can't charge a number someone typed. So Other Amount is a number
field over the products there are: with one at exactly that price it goes on; without one, the closest below and above show and the
person taps one. Never a rounded amount. Whole amounts only.

**The products, 39.** One time (21): every dollar from $1 to $10, then $15, $20, $25, $30, $40, $50, $75, $100, $150, $200, $250.
Monthly (18): the same up to $100. Every dollar where small tips really differ, then steps of at most half the amount
below: 39 and not one for each dollar (350), which a reviewer could take for clutter. The app asks for 150
ids in one question (every dollar to 50, then every fifth), so more can be added in App Store Connect with no new version. Apple has
a price at each: $1 steps to $200, $5 steps to $500, and prices ending in .00 from $1 (https://developer.apple.com/in-app-purchase/).

**One group, one level.** Someone has one monthly tip at a time. Another amount at the same level and length is what Apple calls a
crossgrade: it begins at once (https://developer.apple.com/app-store/subscriptions/), so the new amount is charged that day.
Apple's page promises a refund of the unused days for an upgrade and does not say it for a crossgrade. "Change or Cancel" opens
Apple's own page, which lists every monthly amount and lets someone switch there: that page is Apple's, so Sill's "Are You Sure?"
does not come before it.

Apple tells the developer no names, so nobody from the app lands in the list of sponsors by itself.

## Are You Sure?

A page of its own, every time, for a button and a typed amount alike, the amount in the largest type.

- **One time:** "Tip $25.00 once? Nothing gets unlocked. Sill is free either way."
- **Monthly:** "Just making sure! You're about to tip $5.00 every month. You'll pay $5.00 today, then $5.00 each month until you
  cancel.", then where to cancel, the subscription's name, the privacy policy and the terms.

**One layout, whichever way someone came** (Noah, 2026-12-27: "Shouldn't it be like the monthly they tap $5 where the go back button is
right next to the yes button?"): the amount, the words, and at the bottom Go Back right over "Yes, Tip $25.00". The two never move; only
the words scroll, where they need to. No setting skips the page.

**What keeps a double tap from saying yes is time, not place.** Yes takes no tap for its first 0.7 s, twice as long as a double tap
takes, counted from when the page is up. Go Back answers at once. Measured on the drawing, in points from the top of the screen:

| | The amounts' buttons, list not scrolled | Go Back | Yes |
|---|---|---|---|
| iPhone (402 by 874) | 310 to 420; a typed amount's to 636 | 718 to 768 | 778 to 828 |
| iPhone Duo, closed (466 by 678) | 256 to 366; a typed amount's to 582 | 538 to 588 | 598 to 648 |
| iPad mini (744 by 1133) | 442 to 552; a typed amount's to 748 | 794 to 844 | 854 to 904 |

So Yes comes up under no amount's button there. In a scrolled list, or on the closed Duo with a monthly tip and the test version's lines
over them, a button can be right where Yes comes up, and there the wait alone does it. The number pad on an iPhone has no Done or Return;
an iPad's Return and a hardware keyboard's open the page and never answer it.

The code can't go round it: `TipStore.buy`, the app's one purchase, takes a `ConfirmedTip`, and only `TipFlow.yes` makes one, on
that page. No key answers it. Then Apple's own payment sheet, which asks once more.

What it does not do: Apple alone decides refunds, and looks at nothing of Sill's.

## Afterward

| Apple says | The page |
|---|---|
| Paid, and verified | Thank you, with the amount |
| Canceled | Back at the amounts: no tip, nothing charged |
| Pending (Ask to Buy) | Waiting for approval, nothing charged yet; thanks if it comes while the page is open |
| Failed, or not verified | It didn't go through; the receipts from Apple say for sure |
| (the price changed meanwhile) | Stopped before Apple's sheet; pick again |

Nothing tries again by itself, and one purchase runs at a time. What comes through later is finished by a listener from launch.

## On and off

Apple's rule (https://developer.apple.com/documentation/storekit/product/products(for:)): the App Store returns a product once it is
approved and for sale; the sandbox, which TestFlight and App Review use, asks for neither, only a price and a name. The row shows when
a product came back, so:

| In App Store Connect | App Store version | TestFlight |
|---|---|---|
| No products, or the agreement not Active | No row | No row |
| Products made, not approved yet | No row | The row; nobody is charged |
| Approved, and **Remove from Sale** | No row | The row; nobody is charged |
| Approved, and on sale in every country but the EU's 27 | The row, outside the EU | The row, outside the EU |
| The monthly ones refused or removed from sale | One Time alone, no One Time / Monthly control | Both |

No row means no message. The products can be reviewed while they are off sale: Apple's page says to select Remove from sale for
exactly that
(https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/set-availability-for-in-app-purchases/). That page is about
one-time products; the subscriptions' has the same Remove from Sale and does not repeat the sentence.

The first consumable and the first subscription are reviewed only with a new version of the app, so a version has to carry them once.

The emergency switch is the same Remove from Sale. An app that is running asks again when Settings opens and its answer is an hour old
(`TipJar.holds`); a purchase before that is refused by the App Store, and the page takes the tips away. For the monthly ones it also
stops the renewals of those who have one
(https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-availability-for-an-auto-renewable-subscription/).

## Not in the EU, for now

Twice: the products are not on sale in its 27 countries, and the app shows no row and starts no purchase there (`TipJar.noTipsIn`,
the one list). The country is the App Store's own (`Storefront.current`, its three-letter `countryCode`), read when Settings opens
and again right before a purchase, never kept.

It is the country of the person's **Apple Account**, not where they are. Someone from the US sees tips on a trip to Paris; someone
with a German account sees none in New York. Someone who moves their account into the EU has to cancel their subscriptions first
(https://support.apple.com/en-us/118283), and the row then goes away.

This may not settle by itself whether the developer counts as a "trader" in the EU: Apple's page only speaks of not offering the app
there at all, and does not say what leaving out the purchases changes
(https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/).

## Battery and privacy

One request when Settings opens, none after for an hour unless it failed or the App Store's country changed; a listener that waits.
Nothing at launch but that, nothing at rest. Sill sends and keeps nothing: the purchase is between the person and Apple. By
Apple's own definition ("You are not responsible for disclosing data collected by Apple",
https://developer.apple.com/app-store/app-privacy-details/) the App Privacy answer stays Data Not Collected, and
`PrivacyInfo.xcprivacy` stays as it is. The privacy policy still needs a sentence: today it says Sill on the device talks only to
Sill on the Mac.

## Not in it

No link to another tip page in the app (docs/LAYOUT.md's rule), no tips in Sill for Mac, no Family Sharing, no offers, no server.
