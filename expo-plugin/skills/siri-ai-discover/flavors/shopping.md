# Flavor: Shopping

For apps where people buy things: stores, marketplaces, groceries, food ordering. These are the requests people have of most shopping apps. How to use them is in `SKILL.md`, "Check it against the app's flavor".

| Tool | A person says | Siri answers | Proved by |
|---|---|---|---|
| `GetOrderStatus` | "Where's my order in Basket?" | "Your order from Tuesday has shipped and should arrive tomorrow." | the order's own status or date |
| `GetCart` | "What's in my Basket cart?" | "You have 4 items: oat milk, eggs, bread and 1 more. The total is 18 dollars." | the total |
| `FindProduct` | "Does Basket have oat milk, and how much is it?" | "I found 2: Oat Milk, 4 dollars, in stock, and Oat Milk Barista, 5 dollars, sold out." | a real price |
| `AddToCart` | "Add 2 oat milks to my Basket cart." | Siri confirms first, then "Added 2 oat milks. Your cart is 22 dollars." | the new total |
| `ReorderLastOrder` | "Order the same as last time from Basket." | Siri confirms first, with the total, then "Your 6 items from last time are in your cart, 41 dollars." | the item count |
| `GetOffers` | "Any deals in Basket?" | "3 offers right now: 15 percent off, free delivery and a free coffee." | an offer's own name |

```json
{
  "tools": [
    {
      "name": "GetOrderStatus",
      "title": "Get Order Status",
      "description": "Says where the person's latest order is and when it should arrive.",
      "parameters": []
    },
    {
      "name": "GetCart",
      "title": "Get Cart",
      "description": "Says what is in the person's cart now and the total.",
      "parameters": []
    },
    {
      "name": "FindProduct",
      "title": "Find Product",
      "description": "Says which products match a name, with each one's price and whether it is in stock.",
      "parameters": [
        { "name": "query", "type": "string", "title": "Product", "description": "The product to look for, as the person names it, like 'oat milk'." }
      ]
    },
    {
      "name": "AddToCart",
      "title": "Add to Cart",
      "description": "Adds a product to the person's cart and says the new total.",
      "parameters": [
        { "name": "product", "type": "string", "title": "Product", "description": "The product to add, as the person names it, like 'oat milk'." },
        { "name": "quantity", "type": "int", "title": "Quantity", "description": "How many to add, like 2." }
      ],
      "handWritten": true
    },
    {
      "name": "ReorderLastOrder",
      "title": "Reorder Last Order",
      "description": "Puts everything from the person's last order back in their cart and says the total.",
      "parameters": [],
      "handWritten": true
    },
    {
      "name": "GetOffers",
      "title": "Get Offers",
      "description": "Says how many offers are running now and names up to three.",
      "parameters": []
    }
  ]
}
```

## Watch out for

- **Paying.** A payment sheet, card entry or an address form needs the app on screen, so checkout isn't a tool. Reordering fills the cart; it doesn't pay.
- **Sizes and options.** If a product can't be added without a size or color, `AddToCart` needs a parameter for it, or an answer that says what to choose.
- **Silent failures.** Cart code often returns without an error when there is no cart yet. The function a tool calls must say so, or Siri says it added something it didn't.
- **Sample shops.** Ratings, wishlists and promotions in store templates are often hard-coded. Check there is data behind them.
