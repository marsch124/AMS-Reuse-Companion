# AMS Reuse Companion: specification (0.4.3)

## 1. Purpose
Less friction when buying and selling second-hand. One user, his own devices, iCloud between them.

## 2. Screens
- **Mac:** three columns: Where to look, Item, Results; Sell has two (section 11). Settings in the app's Settings window (⌘,). Menus: New ⌘N, Add an Ad ⇧⌘N, Search ⌘↩, My List ⌘L, Buy ⌘1, Sell ⌘2, New Sale ⌥⌘N, Compare Ads, Add a Site, Remove.
- **iPad:** two columns: Item with Where to look, Results; or the sales and the open one. Settings from the gear. In a narrow window it becomes the iPhone's layout.
- **iPhone:** tabs Looking for, Results, Sell, Settings. Above the keys of Looking for: Back, Next, Search.
- **My list** (a page): every item, newest first, with the lowest fixed price of its ads (without broken, hidden, gone ones and those the search no longer finds), the number of ads, when Tradera was last searched, and "3 new", "2 cheaper". A tap opens the item. New; the bin removes (asks first; its ads go too). **Check all** searches the items one after the other: only the ads, and the start date of those not seen before. Sales and ratings follow when the item is opened. It stops when the key is refused, a limit is reached or there is no internet.
- **First start:** three drawn pictures, once per device, only when there is no item here or in iCloud. Skip at any time.
- **Undo** stands at the foot for 10 seconds after something was removed or hidden. **Settings, Removed** lists every removal, newest first; Put back brings back everything that went in the same moment (an item with its ads and what was said about them).
- Pages with Save: once something was typed, only Cancel or Save closes them, not a swipe. The main button is always in colour, paler until it can be used.
- A new item is saved from the first letter of its description or model; an empty one is never saved.

## 3. Looking for
Description, model, price from and to (either may be empty; typed the wrong way round they are swapped for the search), year (1900 to 2100, this or newer), wishes (separated by commas), price when new, PARAGON project, ticked sites. Kept 0.4 s after the last letter.
- Description, price and Search come first. **More details** holds model, year, wishes, price when new and project; closed, it says in one line what is filled in.
- **Search words:** the model (up to 8 words), else up to 4 words of the description: price and year are taken out, filler words (English and Swedish) are dropped, and it ends before "for", "with", "in", "för", "med" and the like. Each word is a tile he can take away (never the last one). For some 100 common English words the Swedish one is offered. His own choice holds until the item's own words change; "As you typed it" ends it.
- **Look up** opens Prisjakt's search with those words.
- **Fill in the rest:** price from and to and the year are read by plain rules on every device ("at most 10 000 kr", "between 2 000 and 4 000 kr", "from 2023", "newer than 2020"; Swedish too). Without "kr" a number counts as a price only after words like "at most", from 100 on, and never when it looks like a year or a size. Model and wishes are read by Apple's on-device model where it is available. Fills only empty fields, and only with words that stand in the description.
- A new item starts with the sites of the item changed last (sites that are gone are left out); with none, the four built-in ones.

## 4. Where to look
Tradera (inside the app), Blocket, Marketplace, mResell (opened in the browser with the words filled in), and his own sites. The app never reads the web pages of any site.
- The button of a site on Results says when it was last opened for this item, on this device (kept outside the shared file).
- Tradera without a key has a Connect button.
- iPhone: every site is a tile, coloured and ticked when it is searched. iPad and Mac: rows with switches.
- **Add a site:** numbered steps: copy the word, search the site for it, paste the address of the page he gets; the name is suggested from the address. The word, after the site's own name, is replaced by a mark for the words. Can be renamed and removed.

## 5. Tradera
Official service, version 4, reading only. App ID and App Key are put in by him, kept in the keychain (iCloud Keychain syncs them), never in the file or the repository, and sent only to api.tradera.com.
- **Connect, step by step:** make a developer account, create an application, paste the App ID, paste the App Key. The key is tried with one small search ("lampa"): "It works" with the number of ads. Refused: not saved, the page says so. No answer: saved, "not checked yet". The step and the App ID (no secret) are kept while he is at Tradera; the App Key never.
- Settings says "Connected" only when Tradera has answered with this key on this device.
- **By itself:** opening an item (its Results on the iPhone; choosing it on iPad and Mac), coming back to the app, a new key, or the internet coming back searches at once when the item was never searched, was changed since, or was searched more than an hour ago. The old list stays until the new one is there. A refused key is not tried again by itself until it is changed, a reached limit not for 10 minutes (searches, sales and ratings each have their own). When Tradera cannot be reached, what failed is tried again after 15, 30 and then every 60 seconds, only while the app is in front and only with the words it failed with. When the app was left before sales and ratings were in, only those are fetched on the return. Within an hour the same words do not fetch sales and ratings again; at most 25 calls a minute for sales. An item being typed is searched only by Search.
- Search: 50 ads a page, the most fitting ones, inside the price interval. "Lowest price first" also asks Tradera for its cheapest fixed prices, "Ending soonest first" for the auctions that end next; "Show more" fetches the next page of the chosen order.
- **Nothing on Tradera:** said also when he has added ads himself. "Without price limits" and "Fewer words" (one less) search once more; the item stays as it is, the line above the list says what was searched, and the usual price stays that of the item's own words.
- Sold prices: the last 119 days. Tradera gives the oldest first, so when there are more than 500 sales the last 30 days are read instead, and with more than 500 there the last 7 (up to 1 500 sales). The search words must have 3 to 100 letters. When they cannot be fetched, the earlier ones stay with their date and "Try again" fetches only them.
- Sellers' ratings of the last 12 months: up to 100 sellers per search, five at a time, those of the top ads first, each group shown when it is in. An ad says "Checking…" until then. The list keeps its order until all are in, then it is sorted once. A record that could not be read counts 1 point. A shop's bad ratings count like anyone's.
- An auction with a bid has no fixed price; a bid is never compared with the usual price. An ended auction leaves the list by itself.
- The last results of each item are kept on the device (caches). Removing the key removes them.
- **The ad's own page** at Tradera's service (freight, all pictures, whole text, start, town, ended or not) is read for up to 60 ads at the top of the list, five at a time, after sales and ratings, and kept with the results. Those he follows are read again at every search.
- **New and cheaper:** once the list has stood before him for 3 seconds, the next search compares with it. New: not seen before and started after he last looked; when the start is not known, only if the whole answer fits on one page. Cheaper: the fixed price is lower than when he last looked. A first search has nothing new.
- Every sold price shown links to its item on Tradera.
- **Errors:** no internet ("starts by itself when it is back"), key refused (button "Check the key"), everything else (button "Try again").

## 6. Usual price
The middle price of the sold ones, without those marked New and those whose title says broken, locked, for parts, only the box and the like, accessories (a case, a charger and so on, unless it comes along or he looks for one) and other sizes (GB, inches, cm) than his search words name. Each sale can be ticked or unticked; that choice is kept with the item. Fewer than 5 sales: "Too few sales to say". "Most sold between" is the middle half of the sales; the risk page shows it as a band with this ad as a dot.

## 7. Risk
Points; the reasons are always shown, the heaviest first. An estimate, never a verdict.

| What | Points |
|---|---|
| The address carries the site's name but is not the site's | 4 |
| The address is unknown, and he chose a site for it | 1 |
| Price under 55% of the usual | 3 |
| Price under 75% of the usual | 1 |
| No usual price, and under 30% of the price when new | 2 |
| The ad says broken or locked (then its price is not compared) | 1 |
| Swish first (not a shop) | 3 |
| The ad's words ask for payment first, a deposit, BankID, gift cards or crypto | 3 |
| The ad's words lead to WhatsApp or Telegram | 2 |
| The ad's words say the seller is abroad | 1 |
| A shop that takes no card or invoice | 3 |
| A shop that shows no company number | 2 |
| A shop that shows no address | 1 |
| A shop with one of these three not answered | 1 |
| Only bad ratings this year | 3 |
| 2 or more bad ratings this year, more than 5% of all | 2 |
| Seller new on the site | 2 |
| Rating under 4 of 5 (and fewer than 10 ratings this year) | 2 |
| Under 10 ratings this year | 1 |
| No rating, or it could not be read | 1 |
| You can meet and test it, or pay through the site's protection, when under 3 points | −1 |

3 or more: high (red). 1 or 2: some (amber). 0: low (green). Then:
- **Never green** when how he pays is not said, when a shop is not checked, when the price was not compared (no usual price, a running auction, no price), or the ad says broken or locked.
- **At most amber** when the price and what the thing is worth (usual, else new) are both 500 kr or less, or when he can meet, does not pay first, and the ad's own words do not ask for it. Not when the address pretends to be the site.
- **Broken or locked** is read from plain Swedish and English words in title and text, never beside "inte", "ingen", "utan" and the like, and not after words about repairs or "if" (within six words). "Does not work with …" and a damaged box are not faults. These ads come last, except in "Ending soonest first".
- **False address:** the link belongs to no known site, and he chose a site for it, or it carries the name Blocket, Tradera, Facebook, Marketplace or mResell. Only the address is read.
- **Warning words** count only when nothing in the same part of the sentence denies them ("ingen handpenning"; but "ingen frakt, swisha handpenning" counts). "Verifierad med BankID" does not count. Each kind counts once and is quoted.
- **No answer is not a no:** as long as questions about an ad he added are open, it says "2 answers missing" in place of the risk, unless what is known already makes it high. The questions: who sells it, how you pay, can you see it first; for a shop its company number, address, and card or invoice. mResell, known by its address, is not asked about.
- Each ad has the risk as a sign in its corner and its reasons on one line. A tap on either opens: what to do now, what raises it, what is not known, what speaks for the ad.

## 8. Ads he adds
An ad from any site: link, title, price, site, seller (good ratings, no rating shown, new, a shop), how you pay (not said yet, when we meet, through the site protected, Swish first), can he see it first, a shop's three answers, and the ad's own words. Paste, on Results and on the page, takes a link or a whole ad's text apart and picks the site from the link; an unknown address becomes "Another site". Another ad's link replaces everything of the ad before. The asking price is read, not the price when new or the freight. What is typed is kept on the device until Save or Cancel, also when the app is closed. An ad that Tradera also finds shows once, as his own. "Save and add the next" saves and empties the page.
- **Share, Reuse** (iPhone and iPad; the Mac has Paste): takes the link and words another app shares, asks for the item, and leaves the ad in the app's own keychain group on the device. The app adds it once when it comes to the front, and opens that item. Without an item, or when it was removed, a new one is started with the ad's name. No web page is read.
- **How?** shows with drawn pictures how a link is copied. **"Saw a good one? Paste it here."** shows on his return from a site within three hours, at most once a day.
- Freight and fee of other sites are not known to the app, and it says so.

## 9. Results
Kept ads and those he asked about, agreed on or bought stand first, then ads that wait for his answers; those that are gone last. Between them: lowest risk first (then not older than wished, most wishes, lowest price), lowest price first (fixed prices, then bids), or ending soonest first. A star names the wishes the ad's own words fulfil; common English words (charger, keyboard, receipt and so on) are also looked for in Swedish. Only whole words next to each other count, and never beside "utan", "ingen" or "saknas". A calendar says when its title names an older year than wished.
- **The ad's page:** pictures, facts, risk, the ad's own words (warning words red), wishes it does not mention, and every action. "See the ad" leaves the app.
- **Keep / Not for me / Where it stands** (asked, agreed, bought, gone, with the day), price agreed, note, day of the task. Kept per item in the shared file, with the ad's title, price, link, picture address and seller, so a followed Tradera ad stays when the search no longer finds it ("Not in this search any more", or "No longer for sale"). Its risk is never shown lower than it was when he marked it.
- **Cost:** Tradera's buyer's protection as its help page gave it on 30 Dec 2026: 2 kr and 5% of the price, at most 499 kr, from 200 kr on, for private sellers. For shops it is optional and not counted. Plus the cheapest freight the ad names. Pick-up only: neither.
- **Bid at most:** 10% under the usual price, never over the price limit with fee and freight, rounded down to 50 or 10 kr. His own number replaces it.
- **Side by side:** two or three ads; the kept ones are chosen first. Price, with fee and freight, against the usual price, risk, each wish, seller.
- **Write to the seller:** Swedish; asks only what is open (price, fault, wishes not mentioned, year, a shop's details, seeing it, paying, why so cheap), or offers 10% under the price asked, never over the usual price. The app sends nothing.
- **Before you pay** fits the case: Tradera, a shop, meeting, or a stranger. **If it went wrong** (also in Settings): bank, keep everything, the site, police 114 14; Copy all has link, prices, seller, days, note and the ad's words.

## 10. PARAGON
Reads its list of live projects (`share-projects.json`) and adds one line per task to its waiting list (`capture-outbox.jsonl`) in the shared app group. PARAGON files it when it next opens; without a project it goes to the Inbox. The same words for the same ad and project are filed once. Not on the device: no Task, no project field.

## 11. Selling (since 0.4)
**Where.** iPhone: the tab Sell, between Results and Settings. iPad and Mac: the switch Buy | Sell at the top of the first column; Sell shows the list and, beside it, the page. A page at least 740 points wide has two columns (left: what it is, photos, five questions, price, sites; right: buyers, ad, proof), else one. On one column a draft starts with what it is; a sale whose ad is up starts with its buyers; a sold one with what is left to do. The order is chosen when the page opens and does not change under the finger. Colour: plum. Sign: megaphone.

**List.** Selling (newest first), You bought these (ads marked bought that have no sale), Sold (last sold first). A new sale is saved with the first thing said about it; an untouched one never is. A new sale starts with the sites of the last one, else Tradera, Blocket and Marketplace. mResell is not offered: it is a shop.

**From something bought.** More, Sell it, or the list. Title from the ad, model and price when new from the item, price paid from "agreed", else the ad's price. The ad's title, seller and link are kept as where it came from. The same ad gives the same sale on every device.

**Photos.** Tiles by kind of thing (computer, phone, camera, sound, bike, furniture, clothes, kitchen, tool, toy, other), "Another" for more. Camera (iPhone, iPad), Photos, or a file. Each picture is drawn anew: at most 2000 points on the long side, JPEG, without place and camera data. It is kept on the device first, read back, then sent to `Photos/<id>.jpg` in the app's iCloud folder; what could not be sent is tried again at the start and when the app comes to the front. A picture that has not arrived shows a wheel, later a crossed-out cloud, and is looked for again. The file of a removed photo stays, so that Removed and every safety copy can bring it back.
Apple's text reader looks at each photo on the device. Serial number or IMEI, address, phone number, e-mail address, personal number or number plate: the photo stays out of the ad, with the reason. So does a photo not looked at yet, and every proof photo. He can switch each one on or off himself.

**Five questions.** Condition, does it work, faults, what comes with it, how the buyer gets it (fetched, with a town; sent, with the freight he pays himself). One tap each, own words as well. "None" and "Only the thing itself" put the others out.

**Price.** Sold items on Tradera with the rules of section 6: quick = lower quarter, fair = middle, start high = upper quarter, rounded to even sums. Needs at least as many sales as the usual price does. Only sales are fetched, no ads and no sellers, and at most once a day unless asked again. When the thing does not fully work a line says that these are prices for ones that do. His price; the lowest he takes, which is only in the reply "Lowest price".

**What is left.** Price minus fee, minus freight he pays (only when it is sent). Tradera: 10% of the price, at least 3 and at most 200 kr (Tradera's own price list, read 31 Dec 2026; freight and extras are not part of it). Every other site: "Fee not known" until he types it or says there is none. Advice: only fetched, Blocket and Marketplace; can be sent and enough like it sold, Tradera.

**The ad.** Title: what it is and the model. Text: condition, does it work, faults, what comes with it, fetching and freight, price when new, price. On Tradera without price and Swish, which have their own place there. Words the app knows are put into Swedish, others stay; so do well-known names and anything that belongs to a number (a7, 27 in). His own words are kept per site; when price or answers change later he chooses "Write it again" or "Keep mine". "Put my words into Swedish" uses Apple's model on the device where it knows Swedish; an answer that lost or added a number is thrown away. Nothing is ever posted by the app: he copies, opens the site and switches on "The ad is up".

**Buyers.** Name, offer, site, when they can come, note. Order: reserved, then highest offer, then who wrote first; those he said no to last. Reserving one releases the others; if two devices reserved, the later one counts. Replies: still here, lowest price, it is yours, reserved, no thank you, sold; the fitting one is chosen first.

**Not to be cheated.** For sale: nobody needs his card, BankID or a link to pay him. Reserved and fetched: hand over only when the money is in his own Swish. Reserved and sent: only when he sees the money. Buyer on Tradera: send it or hand it over only when Tradera itself says it is paid.

**Proof.** Photos of serial number, receipt, packed parcel and parcel receipt; serial number, parcel number, sent and when. "Copy it all" gives a Swedish text for the site, the bank or the police.

**Sold.** Price, where, to whom, what the site took where the app does not know it, and fetched or sent when both were offered. Fee and freight are kept as they were then. Sold somewhere else: no fee. Then: what he got, each ad to take down, each buyer still waiting. "Not sold after all" takes it back.

## 12. Data
One file, `reuse.json`, in the app's iCloud folder, merged record by record, and inside a record field by field: each field has the time of its own change, and the newest one wins. When a device still on 0.2 made the newer change, its whole record wins, as 0.2 itself does it, because 0.2 cannot say which fields it changed; a removal stays as a mark. Each device keeps its own full copy. An item removed on another device while it is open here leaves an empty page, never another item. One safety copy a day, 60 kept, each read back. Every record keeps the fields this version does not know and writes them back (since 0.2); unknown lists are merged record by record. A newer file says in `least` which format a version must know to write it; without it, or above this version, the file is shown but never written. Since 0.3 the file is format 2 with `least` 1: a device on 0.2 reads and saves it, and keeps what it does not know (what he said about ads, the new fields).
- **First page:** says when iCloud Drive is off (with the way to switch it on), full, or has not answered, and when a change is waiting.

Format 3 since 0.4 (`least` 1): `sales`, `buyers` and `photos` are lists of their own. 0.2 and 0.3 keep them unread and unchanged and go on saving; tested with the real code of both. Removing a sale removes its buyers and photos with one shared moment, so that Undo and Removed bring all of them back.

## 13. Not in this version
Reading the pages of Blocket, Marketplace or other sites: never.

## Its own address (new in 0.4.1, 31 Dec 2026)
- `amsreuse://` opens the app on iPhone, iPad and Mac (CFBundleURLTypes). AMS Walk Through uses it for its step.
- The app comes up as it was left: no page is opened or closed, no data changes. Anything unknown after the address is ignored.
- On the Mac the address comes to the main window; no second window opens.

## Boxes round every field (0.4.2)

Every typed field uses `SeenFieldStyle` (`App/Sources/SeenBox.swift`): a filled box with a thin frame, the same on iPhone, iPad and Mac, day and night. The shared row `Field` (icon, coloured name, box under it) sets it for its content; the message fields and the two fields of "Add a site" set it themselves. Typing starts at the left edge.

## Search in long pick lists (0.4.3)

- `Shared/SearchPick.swift` is the shared list, copied unchanged from AMS-Claude-Rules (app and Share page).
- PARAGON project (item page `item-project`, task page `task-project`): same choices in the same order: "None, tasks go to the Inbox" (pinned), then a project chosen earlier that this device does not list, then PARAGON's list (`ParagonProjects.choices`). Popover on Mac and iPad, sheet on iPhone. While it is open on the task page, Cancel and Send wait.
- My list: with more than 12 items a search field (`list-search`) stands on top and has the cursor. It filters by name the way the shared list does (capitals and accents do not matter, names beginning with the words first). Return opens the first hit. With 12 or fewer nothing changes.
- Share › Reuse: with more than 12 items the radio rows become one "Item" row (`share-item`) that opens the list; the item changed last is still chosen at start.
- Not changed: the menus for site, kind, buyer and how the ad stands (short lists).
- Tests: `Tests/SearchPickTests.swift` (no app needed), `ParagonChoicesTests` in Core, screen test `testFindingAProject`.
