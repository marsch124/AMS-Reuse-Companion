# AMS Reuse Companion: specification (0.1)

## 1. Purpose
Less friction when buying second-hand. Selling comes in the next version. One user, his own devices, iCloud between them.

## 2. Screens
- **Mac:** three columns: Where to look, Item, Results. Settings in the app's Settings window (⌘,). Menus: New Item ⌘N, Add a Find ⇧⌘N, Search ⌘↩, Add a Site, Remove Item.
- **iPad:** two columns: Item with Where to look, Results. Settings from the gear. In a narrow window it becomes the iPhone's layout.
- **iPhone:** tabs Item, Results, Settings.
- Items menu: every item, newest first; New item; Remove this item (asks first; its finds go too).
- A new item is saved from the first letter of its description or model; an empty one is never saved.

## 3. Item
Description, model, price from and to (either may be empty; typed the wrong way round they are swapped for the search), year (1900 to 2100, this or newer), wishes (separated by commas), price when new, PARAGON project, ticked sites. Kept 0.4 s after the last letter.
- **Search words:** the model (up to 8 words), else the first 4 words of the description. Shown under the fields.
- **Look up** opens Prisjakt's search with those words.
- **Fill in the rest:** only where Apple's on-device model is available and the description has 12 letters or more. Fills only empty fields, and only with words that stand in the description.

## 4. Where to look
Tradera (inside the app), Blocket, Marketplace, mResell (opened in the browser with the words filled in), and his own sites. The app never reads the web pages of any site.
- **Add a site:** name, the word he searched there, the address of the page he got. The word, after the site's own name, is replaced by a mark for the words. Can be renamed and removed.

## 5. Tradera
Official service, version 4, reading only. App ID and App Key are typed by him, kept in the keychain (iCloud Keychain syncs them), never in the file or the repository, and sent only to api.tradera.com. A refused key is not saved; without internet it is saved and tried at the next search.
- Search: 50 ads a page, order by relevance, inside the price interval; "Show more" fetches the next page.
- Sold prices: the last 119 days. Tradera gives the oldest first, so when there are more than 500 sales the last 30 days are read instead, and with more than 500 there the last 7 (up to 1 500 sales). The ads show at once; the tile says "Reading the sales…" until these are in. If they cannot be fetched the ads still show and the tile says so. The search words must have 3 to 100 letters for this.
- Sellers' ratings of the last 12 months: up to 100 sellers per search, five at a time, shown together when all are in, asked again at every search. Until these and the sold prices are in, an ad says "Checking the risk…" instead of a risk. A record that could not be read counts 1 point.
- An auction with a bid has no fixed price; a bid is never compared with the usual price.
- The last results of each item are kept on the device (caches). When the item was changed since, or the results are older than an hour, the app says so. Auctions that have ended are left out. Removing the key removes the kept results.
- Every sold price shown links to its item on Tradera.

## 6. Usual price
The middle price of the sold ones, without those marked New and those whose title says broken, for parts, only the box and the like. Fewer than 5 sales: "Too few sales to say".

## 7. Risk
Points; the reasons are always shown, the heaviest first.

| What | Points |
|---|---|
| Price under 55% of the usual | 3 |
| Price under 75% of the usual | 1 |
| Wants payment first (not a shop) | 3 |
| 2 or more bad ratings this year, more than 5% of all | 2 |
| Seller new on the site | 2 |
| Rating under 4 of 5 (and no record of the year) | 2 |
| Under 10 ratings this year | 1 |
| No rating | 1 |
| You can meet and test it, when under 3 points | −1 |

3 or more: high (red). 1 or 2: some (amber). 0: low (green). An estimate, never a verdict.

## 8. Finds
An ad from any site: link, title, price, site, seller (no rating shown, good ratings, new, a shop), wants payment first, can meet. Paste takes a link or a whole ad's text apart; it fills only empty fields and picks the site from the link. An ad that Tradera also finds shows once, as his own.

## 9. Results
Lowest risk first (then not older than wished, most wishes, lowest price), lowest price first, or ending soonest first. A star names the wishes the ad's own words fulfil; common English words (charger, keyboard, receipt and so on) are also looked for in Swedish. Only whole words next to each other count, and never beside "utan", "ingen" or "saknas". A calendar says when its title names an older year than wished.

## 10. PARAGON
Reads its list of live projects (`share-projects.json`) and adds one line per task to its waiting list (`capture-outbox.jsonl`) in the shared app group. PARAGON files it when it next opens; without a project it goes to the Inbox. The same words for the same ad and project are filed once. Not on the device: no Task button, no project field.

## 11. Data
One file, `reuse.json`, in the app's iCloud folder, merged record by record (the newest change wins); a removal stays as a mark. Each device keeps its own full copy. An item removed on another device while it is open here leaves an empty page, never another item. One safety copy a day, 60 kept, each read back. A file from a newer version is shown but never written.

## 12. Not in this version
Selling, sharing an ad from another app's Share button, notices about new ads.
