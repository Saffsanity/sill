# The Tip Jar in Sill for iPhone and iPad

Noah, 2026-12-27: "Let's add the tip jar in before 0.8. [...] it would offer different one-time payments as well as
different monthly payments, the same that GitHub sponsors. [...] So you could also put in a custom amount for one-time or
monthly. Also, if we could add an "Are you sure" screen that displays the amount they typed in, just so that we can have
that as a required step."

Built and switched off (`TipJar.isOn`, false). What turns it on: docs/release-checklist.md, "Tip Jar".

## What it is

- **Where:** Settings › About and Help › Tip Jar, over Sponsors and Contributors. Never a pop-up, badge, reminder or tour card.
- **One time:** $3, $5, $10, $20, $50, $100, or Other Amount. Consumables.
- **Monthly:** $1, $3, $5, $10, $20, $50, or Other Amount. Auto-renewable subscriptions of one month, all in one group at one
  level, so another amount replaces the one before it.
- **A tip unlocks nothing.** Only the Tip Jar's page says a monthly tip runs, to thank for it and to change or cancel it, on
  that device alone. `Tests/checks/tip-jar` reads the sources: nothing outside the Tip Jar can ask whether someone tipped.
- **Every price is the App Store's**, in the person's own currency. The numbers above are the US prices the products are given.

## What differs from what was asked, and why

The App Store sells products at prices set beforehand: an app can't charge a number someone typed. So Other Amount is a number
field over many products, one for each whole dollar: with a product at exactly that price it goes on; without one, the closest
below and above show and the person taps one. Never a rounded amount. Whole amounts only, up to 100 once and 50 a month. The
first 42 products (26 and 16) are in `TipJar.Kind.firstSet`; the other 108 can be added in App Store Connect with no new
version, since the app asks for all 150 and shows what exists.

Apple tells the developer no names, so nobody from the app lands in the list of sponsors by itself.

## Are You Sure?

A page of its own, every time, for a button and a typed amount alike: the amount in the largest type, whether it is one time or
every month, and for a monthly tip what is paid today, that it renews until canceled, where to cancel, the privacy policy and
the terms. "Yes, Tip $25.00" and "Go Back". No setting skips it.

The code can't go round it: `TipStore.buy`, the app's one purchase, takes a `ConfirmedTip`, and only `TipFlow.yes` makes one, on
that page. Yes takes no tap for 0.7 s, so a double tap on an amount is not a yes, and no key answers it. Then Apple's own
payment sheet, which asks once more.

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

## When the row shows

`TipJar.isOn` is true, purchases are allowed on the device, and the App Store returned at least one of the products. It returns
none while they are not set up, while the Paid Apps Agreement is not active, in a country they are not sold in, and offline: then
there is no row, and nothing says so. One kind alone (Apple refused the other): that one, with no One Time | Monthly control.

## Battery and privacy

One request when Settings first opens, none after unless it failed or the App Store's country changed; a listener that waits.
Nothing at launch but that, nothing at rest. Sill sends and keeps nothing: the purchase is between the person and Apple. By
Apple's own definition ("You are not responsible for disclosing data collected by Apple",
https://developer.apple.com/app-store/app-privacy-details/) the App Privacy answer stays Data Not Collected, and
`PrivacyInfo.xcprivacy` stays as it is. The privacy policy still needs a sentence: today it says Sill on the device talks only to
Sill on the Mac.

## Not in it

No link to another tip page in the app (docs/LAYOUT.md's rule), no tips in Sill for Mac, no Family Sharing, no offers, no server.
