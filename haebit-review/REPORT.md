# Haebit site — review before publishing

**Status: built and checked locally. NOT pushed and NOT deployed.** Nothing customers can see has changed.
The storefront commit is on a local branch `haebit-site` in `lionelite/peptide-science-animations-store`
(on top of `master` 51084ce). A copy is in `haebit-site.patch` in this folder (`git am haebit-site.patch`).

Link once published: `lionelitewellness.com/haebit`. Old `/skincare` links redirect there.

## Screenshots (`screenshots/`)
Home, product and terms pages at 375 / 768 / 1440, plus the bag at 375 and 1440, and the sticky mobile
add-to-bag bar (`sticky-375.png`).

## What I checked (on a local production build)
- No horizontal scroll at any width. No broken images. Every image has alt text.
- No console errors from Haebit code. The only errors are scripts this sandbox blocks: Stripe.js, Google
  Analytics and the Orchids scripts. Every store page loads these; they will load in production.
- Tap targets are 44px or more. The exceptions are links inside sentences and checkboxes whose whole
  label is the tap area.
- Text contrast is 4.5:1 or better. I calculated each colour pair.
- The store's own tests pass (17/17). Checkout prices still come from the server price list.
- The research store is unchanged. Its bag is still dark and gold, with research terms and its offers.
- The signup form rejects bad emails, and rejects SMS without a valid number. It does not send anything
  until a Haebit Klaviyo list is set.

## Done
- **Separate site** at `/haebit` with its own header, footer, logo mark, fonts (Fraunces serif and
  Nunito Sans), palette and page titles. It has no Wellness navigation and no peptide products.
- **Home:** hero, a 4-product edit with add-to-bag, why Korean skincare, a morning/evening routine builder,
  review and clip slots (no reviews invented), the brand story, email + SMS signup, and the Haebit footer.
- **Product page:** gallery, price and size, how to use, key ingredients in plain words, who it's for,
  accordions (full ingredients, cautions plus a cosmetic disclaimer, shipping and returns), trust notes,
  "Complete your routine", sticky add-to-bag on mobile, and Product data for Google.
- **Bag and checkout:** the same secure, server-priced Stripe checkout, restyled for Haebit. Research
  offers are hidden from a skincare-only bag.
- **Analytics:** GA4 and TikTok events for view item, add to cart, begin checkout and signup.
- **Domain-ready:** to move Haebit to its own domain later, set `HAEBIT_HOSTS=haebit.com` and point the
  domain at the project. No rebuild.

## Design references (principles only)
- **rhode:** one product per screen in the hero, lots of space, quiet type.
- **Glossier:** product cards with warm tiles, the price always shown, one clear pill-shaped button.
- **Summer Fridays:** a warm sand and peach palette, and a short bag-to-checkout flow in a drawer.
- **Aesop:** the brand story's left-aligned editorial serif and narrow reading width.

The reference sites can't be reached from this sandbox, so I worked from their known design, not fresh
screenshots.

## Choices you should know about (claims we can back up)
- **"Korean-inspired", not "Korean-made".** I don't know where the serum is made. If it's made in Korea,
  tell me and I'll say so.
- **"The edit", not "Bestsellers".** Only one product is on sale, so "bestsellers" would be untrue.
- **The other products show "Coming soon"**, with no price and no buy button. They are the Rice Glow
  Toner, Collagen Jelly Cream and Overnight Gel Mask from the launch kit. I left out a cleanser and an
  SPF because they aren't in the kit. The routine says "your gentle cleanser" and "your daily sunscreen".
- **No bundle discount is offered yet.** You haven't set one. A bundle is one line in `lib/pricing.ts`.
- **"Damaged? We fix it", not "Easy returns".** Your terms only cover damaged or wrong items.
- **The serum photo shows the Lion Elite Beauty label** because that is what ships. The product page
  says so. The texture frame is a drawing and is labelled "illustration".
- **The site says "sold and shipped by Lion Elite Wellness" in small print** in the footer and terms. The
  legal seller has to be named. Tell me if you sell under a different name.

## What I need from you
1. **Approval** to push and deploy.
2. **Product photos:** the serum in Haebit packaging (or approval to keep the current bottle), a texture
   shot, and model and lifestyle photos of diverse women in warm, consistent light.
3. **For each upcoming product:** price, size, full ingredient list, and the supplier's claims and
   documents. Also the serum's full ingredient list (INCI) for the product page.
4. **Supplier details:** where the serum is made (for the Korean claim) and its shelf life once opened.
5. **Klaviyo:** create a **Haebit** list. Don't reuse the research lists. Then set
   `HAEBIT_KLAVIYO_LIST_ID` and `NEXT_PUBLIC_KLAVIYO_COMPANY_ID` in Vercel. Also set up a welcome flow
   with a real 10% code. **The form promises 10% off, so don't launch it without the code.** If you want
   texts, turn on SMS in Klaviyo.
6. **TikTok pixel ID** (`NEXT_PUBLIC_TIKTOK_PIXEL_ID`).
7. **Links** for TikTok Shop, Amazon, TikTok and Instagram (`NEXT_PUBLIC_HAEBIT_*_URL`). The footer
   says "soon" until they're set.
8. **Policies:** a Haebit privacy policy, needed for SMS and email signups, and a real return policy if
   you want to say "easy returns".

## Still to do (not done yet)
- Order numbers still start `LEW-`. Receipt emails, and the Zelle and Cash App payee, still say Lion
  Elite Wellness.
- The bag is shared with the research store. A shopper with research items in their bag will see them
  on Haebit too.
- No purchase event for TikTok and GA4 yet. It needs a hook in the order-confirmation step.
- The "Clear cart" link in the bag sits close to the divider. This layout comes from the shared drawer.
