# Papped for iPhone

> You're famous to twelve people.

Real people and their real photos. Post your own, or let your friends catch you. Easy to add, hard to fake.

## How it works

| Word | What it means |
| --- | --- |
| **Caught** | A friend took your photo. Keep it and it's posted to your friends. |
| **Post** | Up to eight photos, from your gallery or the camera, with a few words. Friends only. |
| **Taken in Papped** | The photo came straight from Papped's camera. |
| **Named** | Somebody put your name on a photo. Nobody else sees it until you say yes. |
| **Heart, emoji or sticker** | How you react to a photo, a comment or a message. Your face sticks to it. There's no public count. |
| **Right now** | A few words or a photo next to your face, gone in a day. |
| **Nights** | The good photos from each night out, already found, on your phone. |
| **Papped by** | How many *different* people have posted a photo of you that you said yes to. The same friend counts once. |
| **Article** | For when one photo isn't enough: a cover, a headline and whatever goes inside. Whenever you like. |
| **What's on** | Nights out, shot by the people who were there. |

## Run it

Needs Xcode 27 and an iPhone on iOS 26 or later.

1. Open `Papped.xcodeproj` and choose your team under Signing.
2. Pick your iPhone and press Run. After the first install it works over Wi-Fi.

There are no packages to install. `PappedServer` in `Info.plist` is empty, so the app works between nearby phones only. Put the server's address there to switch on accounts, usernames and delivery anywhere.

## Find your way around

| Folder | What's in it |
| --- | --- |
| `App` | Entry point, router and tabs |
| `Model` | What's saved, secret keys, and delivery between phones |
| `Features/SignUp` | Text to prove your number, press pass, face check |
| `Features/Home` | Feed, covers, reader and PDF export |
| `Features/Create` | Posting photos, and the article editor |
| `Features/Camera` | Shooting and developing |
| `Features/Friends`, `Features/Profile` | Friends, chat, links, profiles and settings |
| `Shared` | Paper, motion, posters, reporting and blocking |
| `../PappedKit` | Colours, fonts and the photo shelf, used by the app and the widget |
| `../PappedWidget` | The Home Screen widget |

More in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), [docs/PRODUCT.md](docs/PRODUCT.md) and [docs/LAUNCH.md](docs/LAUNCH.md).

## Not switched on yet

- **Accounts and delivery anywhere.** Built and tested against a server on one Mac. It needs a rented server and a phone number that receives texts.
- **Notifications and web links.** Both need a paid Apple developer account.
- **An outside security check.** Do this before promising anyone it's as private as WhatsApp. Chat keys don't change with each message yet.

## Not in git

- `Papped/Resources/Mine.xcassets`: the example photos. They show real people, so a fresh clone shows blank frames.
