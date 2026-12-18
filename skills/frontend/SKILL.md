---
name: frontend
category: Frontend
description: "Use when writing or editing frontend code: React components, data loading, saving, forms, dialogs, styling. Holds this team's stack and how it builds screens: Base UI + shadcn, TanStack Query with a query key factory, Suspense around data areas, react-hook-form, theme tokens only. Not a React tutorial."
metadata:
  gate-paths: "**/*.tsx, **/*.jsx"
---

# Frontend

How this team builds screens. React itself you already know; this is the house style.

## Stack

| Job | Use | Never |
|-----|-----|-------|
| UI primitives | Base UI, through shadcn's `components/ui/` | Radix |
| Styling | Tailwind v4 + theme tokens | hard-coded colors or sizes |
| Server data | TanStack Query + `@lukemorales/query-key-factory` | inline `queryKey` arrays |
| Forms | react-hook-form + zod | a `useState` per field |
| Client state | zustand, only for state no server owns | server data in a store |
| Pop-ups | the dialog in `components/ui/` | `alert`, `confirm`, `prompt` |
| Icons / toasts / dates | lucide / sonner / date-fns | |
| Router | TanStack Router (Vite apps); keep Next.js or Astro where a repo has it | |
| Tests / lint | Vitest + Testing Library / oxlint | |

## Server data

One key file per feature, in `features/<name>/queries/`. Import it directly, never through a merged root.

```ts
// features/orders/queries/orders.ts
export const orders = createQueryKeys("orders", {
  list: (filters: OrderFilters) => ({
    queryKey: [filters],
    queryFn: () => api.listOrders(filters),
  }),
  detail: (id: string) => ({
    queryKey: [id],
    queryFn: () => api.getOrder(id),
  }),
});

// in a component
const { data: order } = useSuspenseQuery(orders.detail(id));
```

## Saving changes

Wait for the server, then update the cache from its answer. Show the save in progress on the button.
Update the screen instantly only for quick toggles, like a star or a checkbox, and roll back on failure.

```ts
const save = useMutation({
  mutationFn: api.updateOrder,
  onSuccess: (order) => {
    queryClient.setQueryData(orders.detail(order.id).queryKey, order);
    queryClient.invalidateQueries({ queryKey: orders.list._def });
  },
});

<Button disabled={save.isPending} onClick={() => save.mutate(form)}>Save</Button>
```

## Loading

Draw the page frame at once: title, tabs, buttons. Put a Suspense boundary only around each area that waits for data, with a skeleton shaped like the final content.

```tsx
// BAD: the whole page waits, then jumps
if (isPending) return <p>Loading…</p>;

// GOOD: the frame is there at once; only the list waits
<PageHeader title="Orders" actions={<NewOrderButton />} />
<Suspense fallback={<OrderListSkeleton />}>
  <OrderList />
</Suspense>
```

Every Suspense boundary sits inside an error boundary (the route's `errorComponent`, or one around the area). A failed background reload keeps the loaded data on screen; `useSuspenseQuery` only throws when there is nothing to show.

## Forms

react-hook-form with a zod schema from the feature's `schemas/` folder.

```tsx
const form = useForm<NewOrder>({ resolver: zodResolver(newOrderSchema) });
```

## Pop-ups

```tsx
// BAD: the browser's own box, unstyled and blocking
if (confirm("Delete this order?")) remove.mutate(id);

// GOOD: the project's dialog
<AlertDialog>
  <AlertDialogTrigger render={<Button variant="destructive">Delete</Button>} />
  <AlertDialogContent>
    <AlertDialogTitle>Delete this order?</AlertDialogTitle>
    <AlertDialogAction onClick={() => remove.mutate(id)}>Delete</AlertDialogAction>
  </AlertDialogContent>
</AlertDialog>
```

Use the names your `components/ui/alert-dialog.tsx` exports.

## Effects

Almost never write `useEffect`. Instead:

- **Derived values:** compute them during render.
- **Responding to a click or submit:** do it in the event handler.
- **Loading data:** a query.
- **Resetting state when a prop changes:** give the component a `key`.

Keep `useEffect` for syncing with something outside React: a subscription, a browser API, a third-party widget.

## Styling

Every color and size comes from a theme token in the CSS file. Dark mode swaps the tokens, so your components never write `dark:`.

```tsx
// BAD: hard-coded values, and a dark: class in an app component
<p className="text-[#e11d48] w-[37px] text-red-500 dark:text-red-300">…</p>
<p style={{ color: "var(--over)" }}>…</p>

// GOOD: tokens, as classes
<p className="text-destructive w-9">…</p>
<p className="text-(--over)">…</p>
```

Inline `style` only for values known at run time, like a progress bar's width.
shadcn's generated files in `components/ui/` keep their own `dark:` classes; leave them.

## Rules

1. **Always build primitives on Base UI**, through `components/ui/` — never import Radix.
2. **Always get query keys and functions from the feature's key factory** — never an inline `queryKey: [...]`.
3. **Always wait for the server before updating the screen** — instant updates only for quick toggles, with rollback.
4. **Always draw the page frame at once** — Suspense only around the areas that wait for data.
5. **Always give a Suspense boundary a skeleton shaped like the content**, inside an error boundary.
6. **Always build forms with react-hook-form and a zod schema.**
7. **Never use `alert`, `confirm` or `prompt`** — use the project's dialog.
8. **Never write `useEffect` for derived values, events or data loading.**
9. **Never hard-code a color or size** — no hex, no `-[#…]`, no `text-red-500`, no `w-[37px]`.
10. **Never write `dark:` in app components** — the tokens swap.
11. **Never put server data in zustand** — the query cache owns it.
