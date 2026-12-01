
The suite beside the source is the `ImageFigure` group in `site-elements-a.test.tsx` (`packages/web/packages/ui/src/__tests__/site-elements-a.test.tsx`); vectors derived from it name its tests. The remaining vectors are derived from the source and have no test yet.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| image-figure-001 | render-image-when-available, image-alt-text, lazy-loading, async-decoding, caption-when-present | Render with `src` of `/files/run.png`, `alt` of `Run diagram`, `caption` of `Five phases` (test "renders a lazy image and a caption") | The image found by alt text `Run diagram` has `src` `/files/run.png`, `loading` `lazy` and `decoding` `async`; a `figcaption` has the text `Five phases` |
| image-figure-002 | placeholder-when-no-src, placeholder-role, placeholder-height | Render with `alt` of `Run diagram` and no `src` (test "shows the unavailable box when there is no src") | No `img` element exists; the box with `data-slot` `image-figure-unavailable` has `role` `img`, `aria-label` `Run diagram` and class `h-[150px]` |
| image-figure-003 | placeholder-on-load-error | Render with `src` of `/missing.png` and `alt` of `Missing`; fire an error event on the `img` (test "swaps to the unavailable box when the image fails to load") | No `img` element exists and the unavailable box is present |
| image-figure-004 | placeholder-when-no-src | Render with `src` of the empty string and `alt` of `Empty` | No `img` element exists and the unavailable box is present |
| image-figure-005 | no-caption-when-falsy | Render with `src` of `/a.png`, `alt` of `A`, and no `caption` | No `figcaption` element exists |
| image-figure-006 | no-caption-when-falsy | Render with `src` of `/a.png`, `alt` of `A`, and `caption` of the empty string | No `figcaption` element exists |
| image-figure-007 | caption-when-present, caption-rich-content | Render with no `src`, `alt` of `A`, and `caption` of an element containing the text `Note` | The unavailable box is present and a `figcaption` contains the element with the text `Note` |
| image-figure-008 | retry-on-new-src | Render with `src` of `/missing.png`; fire an error event on the `img`; rerender with `src` of `/found.png` | After the rerender the `img` is present with `src` `/found.png` and the unavailable box is gone |
| image-figure-009 | render-figure, zero-figure-margin, merge-class-name | Render with `className` of `ml-4` | The element with `data-slot` `image-figure` is a `figure` with classes `m-0` and `ml-4` |
| image-figure-010 | responsive-image | Render with `src` of `/a.png` and `alt` of `A` | The `img` carries classes `block`, `h-auto` and `max-w-full` |
| image-figure-011 | placeholder-text-hidden, placeholder-stripes | Render with no `src` and `alt` of `A` | The text `Image unavailable` sits in an element with `aria-hidden` of `true`; the box class list holds the repeating 135 degree gradient |

