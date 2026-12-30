# Papped for iPhone

> You're famous to twelve people.

You don't post yourself. Your friends do it for you: they photograph you, you decide what's kept, and everyone else sees it.

## How it works

| Word | What it means |
| --- | --- |
| **Caught** | A friend took your photo. Keep it and it's posted to your friends. |
| **Circle** | How you say you like a photo. Only the person in it finds out. There's no public count. |
| **Papped by** | How many *different* people have photographed you. The same friend counts once. |
| **Article** | For when one photo isn't enough: a cover, a headline and whatever goes inside. Whenever you like. |
| **What's on** | Nights out, shot by the people who were there. |

## Run it

Needs Xcode 27 and an iPhone on iOS 26 or later.

1. Open `Papped.xcodeproj` and choose your team under Signing.
2. Pick your iPhone and press Run. After the first install it works over Wi-Fi.

There are no packages to install and no keys to add.

## Find your way around

| Folder | What's in it |
| --- | --- |
| `App` | Entry point, router and tabs |
| `Model` | What's saved, secret keys, and delivery between phones |
| `Features/SignUp` | Welcome and press pass |
| `Features/Home` | Feed, covers, reader and PDF export |
| `Features/Create` | The article editor |
| `Features/Camera` | Shooting and developing |
| `Features/People`, `Features/Profile` | Friends, profiles, photos and settings |
| `Shared` | Paper, motion, posters, reporting and blocking |
| `../PappedKit` | Colours, fonts and the photo shelf, used by the app and the widget |
| `../PappedWidget` | The Home Screen widget |

More in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), [docs/PRODUCT.md](docs/PRODUCT.md) and [docs/LAUNCH.md](docs/LAUNCH.md).

## Not built yet

- **Friends far away.** Photos and articles reach a friend when you're near them, or when a friend you share is. Going live needs a server that passes sealed parcels along.
- **Moderation.** Reports are stored on the phone. They need somewhere to go before launch.

## Not in git

- `Papped/Resources/Mine.xcassets`: the example photos. They show real people, so a fresh clone shows blank frames.
