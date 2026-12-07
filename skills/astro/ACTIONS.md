# Actions — Type-Safe Mutations and Forms

Astro Actions are typed calls from client to server. They parse JSON or form data and validate input for you. Defined in `src/actions/index.ts`.

## Contents

- Defining an action
- Calling from an island
- Forms without JavaScript
- Error handling
- Organizing actions
- Actions vs endpoints
- Rules

## Defining an Action

```ts
// src/actions/index.ts
import { defineAction, ActionError } from 'astro:actions';
import { z } from 'astro/zod';

export const server = {
  requestQuote: defineAction({
    input: z.object({
      name: z.string().min(2),
      email: z.email(),
      productId: z.string(),
      quantity: z.number().int().min(1).max(50),
    }),
    handler: async ({ name, email, productId, quantity }) => {
      const product = await findProduct(productId);
      if (!product) {
        throw new ActionError({ code: 'NOT_FOUND', message: 'That product is no longer available.' });
      }
      const quote = await createQuote({ name, email, product, quantity });
      return { id: quote.id };
    },
  }),
};
```

`input` validates before `handler` runs. On failure, `handler` is never called.

## Calling From an Island

```tsx
import { actions } from 'astro:actions';

const { data, error } = await actions.requestQuote({ name, email, productId, quantity: 2 });

if (error) {
  setMessage(error.message);
} else {
  window.location.href = `/quotes/${data.id}`;
}
```

```ts
// BAD: actions do not throw on the client — this catch never runs for an ActionError
try { await actions.requestQuote(input); } catch (e) { … }
```

Always check `error` on the returned object.

## Forms Without JavaScript

Set `accept: 'form'` to receive `FormData`, then post the form straight to the action. It works with JavaScript disabled.

```ts
// src/actions/index.ts
export const server = {
  subscribe: defineAction({
    accept: 'form',
    input: z.object({
      email: z.email('Enter a valid email'),
      consent: z.boolean(),
    }),
    handler: async ({ email, consent }) => {
      if (!consent) {
        throw new ActionError({ code: 'BAD_REQUEST', message: 'Please accept the privacy policy.' });
      }
      await addSubscriber(email);
      return { ok: true };
    },
  }),
};
```

```astro
---
// src/pages/newsletter.astro
import { actions, isInputError } from 'astro:actions';

export const prerender = false;   // the route must handle POST

const result = Astro.getActionResult(actions.subscribe);
if (result && !result.error) return Astro.redirect('/thanks');

const inputErrors = isInputError(result?.error) ? result.error.fields : {};
---

<form method="POST" action={actions.subscribe}>
  <label for="email">Email</label>
  <input id="email" name="email" type="email" required aria-describedby="email-error" />
  {inputErrors.email && <p id="email-error">{inputErrors.email.join(', ')}</p>}

  <label>
    <input name="consent" type="checkbox" />
    I accept the privacy policy
  </label>

  {result?.error && !isInputError(result.error) && <p>{result.error.message}</p>}

  <button type="submit">Subscribe</button>
</form>
```

- `action={actions.subscribe}` — Astro writes the right URL.
- `Astro.getActionResult()` returns `{ data, error }` after a POST, or `undefined` otherwise.
- Redirect on success (POST-redirect-GET) so a refresh does not resubmit.
- The page must be on-demand to receive a POST.

## Error Handling

### Per-Field Validation Errors

```ts
import { isInputError } from 'astro:actions';

if (isInputError(error)) {
  const messages = error.fields.email;   // string[] | undefined
}
```

`error.fields` is keyed by input name. Messages written in the zod schema flow through — write them there, in the user's language, not in the component.

### Structured Server Errors

```ts
throw new ActionError({ code: 'UNAUTHORIZED', message: 'Please sign in.' });
```

Common codes: `BAD_REQUEST`, `UNAUTHORIZED`, `FORBIDDEN`, `NOT_FOUND`, `CONFLICT`, `TOO_MANY_REQUESTS`, `INTERNAL_SERVER_ERROR`. Each maps to an HTTP status.

```ts
// BAD: a raw exception becomes a generic 500 with no usable message
handler: async (input) => {
  return await paymentApi.charge(input);
};

// GOOD
handler: async (input) => {
  try {
    return await paymentApi.charge(input);
  } catch {
    throw new ActionError({ code: 'INTERNAL_SERVER_ERROR', message: 'Payment failed. Try again.' });
  }
};
```

## Organizing Actions

```ts
// src/actions/orders.ts
import { defineAction } from 'astro:actions';

export const orders = {
  requestQuote: defineAction({ /* … */ }),
  cancel: defineAction({ /* … */ }),
};
```

```ts
// src/actions/index.ts
import { orders } from './orders';
import { contact } from './contact';

export const server = { orders, contact };
```

Called as `actions.orders.requestQuote(...)`. Once there are more than a couple, keep `index.ts` a pure barrel.

## Actions vs Endpoints

| Use | For |
|---|---|
| **Action** | Mutations from your own UI — forms, submissions, typed input |
| **Endpoint** (`src/pages/api/*.ts`) | Third-party consumers, webhooks, cached `GET` of JSON, custom headers |

A cached data lookup is a `GET` with a TTL — an endpoint. A quote request is a validated mutation — an action.

## Rules

1. Always define `input` with zod — an action without it is an unvalidated public endpoint.
2. Write validation messages in the schema, in the user's language.
3. Use `accept: 'form'` plus `Astro.getActionResult` so forms work without JavaScript.
4. Set `prerender = false` on any page that receives a POST.
5. Always redirect after a successful form POST.
6. Check `error` on the result; actions do not throw on the client.
7. Throw `ActionError` with a specific `code`; never let raw exceptions escape a handler.
8. Never trust `input` beyond its shape — an id still needs an authorization check.
9. Namespace actions by domain once there are more than a handful.
