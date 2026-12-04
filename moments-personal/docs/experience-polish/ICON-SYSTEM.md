# Moments icon system — Curved / Broken

Navigation uses Broken calendar/paper and an original peeled-sticker symbol; selected states use Bold. Utility icons use Iconly Curved/Broken or original matching symbols. Existing theme tint, labels, actions and hit targets retained; no external runtime dependency. Brand candidate only; no new home-screen AppIcon chosen yet.

Piqo Design Iconly v2 free commercial/noncommercial project use: https://piqodesign.gumroad.com/l/iconly and https://dribbble.com/shots/15204954-Freebie-Iconly-Curved . Source pinned to https://github.com/jrgarciadev/react-iconly/tree/5cebf6e6f79a0c06f8c1de97b2b30fa9115325b1/website/icons ; wrapper MIT license retained below. Original glyphs separately authored. No resale or independent redistribution of upstream packs.

- calendar: Iconly Broken/Calendar.svg
- calendar-selected: Iconly Bold/Calendar.svg
- book.closed: Iconly Broken/Paper.svg
- book.closed-selected: Iconly Bold/Paper.svg
- camera: Iconly Curved/Camera.svg
- photo: Iconly Curved/Image.svg
- magnifyingglass: Iconly Curved/Search.svg
- slider.horizontal.3: Iconly Curved/Filter.svg
- photo.on.rectangle: Iconly Curved/Image2.svg
- lock: Iconly Curved/Lock.svg
- trash: Iconly Broken/Delete.svg
- chevron.left: Iconly Curved/ChevronLeft.svg
- chevron.right: Iconly Curved/ChevronRight.svg
- pencil: Iconly Curved/Edit.svg
- doc.plaintext: Iconly Curved/Document.svg
- photo.badge.exclamationmark: Iconly Curved/PaperFail.svg

Original: square.grid.2x2, square.grid.2x2-selected, plus, checkmark, checkmark.circle.fill, ellipsis, arrow.uturn.backward, arrow.uturn.forward, rotate.right, circle.dashed, text.cursor, minus.magnifyingglass, plus.magnifyingglass, arrow.up.left.and.arrow.down.right, brand.

MIT License

Copyright (c) 2017 Junior García

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

Open [lightweight demo](iconly-preview.html) locally in the checkout. Native asset loading and UI CI pending. No change to product routes, data or photo/gesture behavior.


**2026-12-04 P0 launch recovery:** design retained, runtime application temporarily disabled/reverted while investigating device signal 11. Do not re-enable before isolated validation and successful over-install launch. No data change.


## Active brand and icon system (2026-12-04)
User authorized completion without waiting for CI. Adopt the existing continuous lowercase m monogram with interrupted final stroke and dot, in warm ivory #FFF8EF on muted rose #A96877. The dot is a small captured moment. [Exact vector artwork](brand-app-icon.svg) and an opaque RGB 1024×1024 PNG are committed. iOS supplies the desktop corner mask; no transparency, gradients or text. AppIcon is explicitly present in the same catalog as the approved Curved/Broken glyphs. The XcodeGen setting explicitly selects AppIcon, resolving the earlier missing-set configuration. Keep the established route AnyView boundaries and no data changes. MomentIcon loads bundled template images through UIImage with system fallback; selected destinations use the matching Bold asset, and ordinary glyphs inherit current theme tint. Existing native menu labels intentionally remain SF Symbols; no new SDK or SVG runtime parser. Asset name tests cover all bundled names. Static PNG generation verified by decoding all pixel bytes; Xcode asset compilation and native aesthetic acceptance are for the user's device pass, not claimed here.
