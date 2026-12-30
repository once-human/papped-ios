# Architecture

SwiftUI, iOS 26, no third-party code.

## Shape

- `Store` is the single source of truth. It saves one JSON file, plus one JPEG per photo. New saved fields are always optional, so an older save still opens. A save that can't be read is copied aside, never overwritten.
- `Router` holds the selected tab, one navigation path per tab, and anything covering the whole screen (camera, darkroom, "It's out").
- `Page { content } glass: { controls }` is the layering rule. Anything you'd hold is paper and gets the texture. Anything you press or look through is Liquid Glass and sits above it.

## Keys

`Identity` holds two keys made on the phone and kept in its Keychain: one signs, one opens. The public halves are a friend's `card`, and their id is a hash of it, so nobody can claim an id without the keys behind it. When two people add each other both phones show the same six digits. Losing the phone loses the key.

## Moving things between phones

`Nearby` finds phones with MultipeerConnectivity. `Line` proves who is on the other end and encrypts everything after that. `Nearby` knows nothing about photos: it asks its `Desk`, which is `Store` (see `Delivery.swift`).

1. Things wait in `Store.data.mail` as `Letter`s: a photo you took of somebody, a photo of you that you kept, a circle, an article.
2. A friend in range gets theirs directly. A letter is removed only once the other phone confirms.
3. For friends who aren't there, each letter is sealed into a `Parcel` that only they can open and offered to friends who know them. Which friends you share is compared without naming them.
4. The carrier hands it over and brings back a signed receipt. Parcels are thrown away after three weeks, 80 at most.

Received data is checked before it's saved: size, image dimensions, counts, repeats, and whether the sender is a friend and not blocked. Names always come from your own friends list, never from the message.

## When there's a server

Photos should arrive wherever people are, and that needs a server. It can empty the same `mail` queue with the same `Parcel`s, so it would pass things along without being able to open them.

## The widget

The app copies up to six small photos of friends to a folder it shares with the widget (`WidgetShelf`). Examples are used only until a real one arrives.

## Memory

There's no limit on photos, so nothing small may load a full-size image. `Photo` uses `Store.thumb` below 230 points wide. The darkroom takes 36 frames at a time.

## Tests

- `Rehearsal.swift` runs three people's `Store`s against each other: carrying, receipts, posting, circling, articles, limits and old saves. `-testshots -tour <screens>` runs it and pictures each screen.
- `PappedUITests/Flow.swift` taps through the app. It needs a paid developer account or a free app slot on the phone.

Both work in debug builds only, in a temporary folder.
