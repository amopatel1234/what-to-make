# Website import testing

The checked-in HTML fixtures are anonymized, and the transport tests stub HTTP and DNS. The BBC Food recipe reported on #68 supplied examples of ingredient line formats. The fixture uses a synthetic page and host, so the test does not depend on the live page or claim to reproduce its full markup.

| Input | Expected result | Coverage |
| --- | --- | --- |
| Recipe JSON-LD in one script, arrays, nested objects, or an editorial graph | Offer the usable recipe candidates and retain supported metadata | `WebsiteRecipeParserTests`, `WebsiteHTMLFetcherTests` |
| Safe redirect to a recipe page | Keep the submitted URL, resolve relative images against the final page | `WebsiteHTMLFetcherTests` |
| Image object with an unsupported first URL and a usable web URL | Use the first usable URL in the object | `editorial-recipe.html` |
| Malformed JSON-LD beside a valid script | Use the valid recipe | `graph-recipes.html` |
| Article, missing recipe metadata, or malformed-only JSON-LD | Explain the error and allow a retry or manual entry | Parser, fetcher, and website-import UI tests |
| Non-HTML response, HTTP error, oversized body, or unavailable website | Stop with the corresponding recoverable error | `WebsiteHTMLFetcherTests` |
| Unsafe destination or redirect | Reject before making the unsafe request | `WebsiteURLPolicyTests`, `WebsiteHTMLFetcherTests` |
| Slow request or cancellation | Bound the request, stop on cancellation, and leave the draft editable | Fetcher and website-import UI tests |
| Exact duplicate source URL | Keep the saved recipe and surface the duplicate error | `RecipeIngredientPersistenceTests` |

The current importer uses structured recipe metadata independently of Apple Intelligence availability. An unstructured page remains unsupported until the optional fallback in #67 is implemented. Social video and sites that block retrieval are outside this release.

For simulator verification, run the unit and snapshot suite and the website-import tests in `WeeklyMenuUITests`. Review the loading, error, review, and saved-source captures in the UI result bundle. For a device accessibility check, enable VoiceOver, confirm the URL field is named, start and stop an import, then verify that an import error is announced and that Cancel returns to the editable draft.
