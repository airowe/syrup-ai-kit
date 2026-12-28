# Flavor: Social

For apps where people post and follow each other: social networks, communities, forums, messaging. These are the requests people have of most social apps. How to use them is in `SKILL.md`, "Check it against the app's flavor".

| Tool | A person says | Siri answers | Proved by |
|---|---|---|---|
| `GetUnreadNotifications` | "How many notifications do I have in Perch?" | "You have 3 unread notifications, the latest from Ana and Ben." | the count or a name |
| `GetUnreadMessages` | "Any new messages in Perch?" | "2 unread conversations, with Ana and Ben." | a name |
| `CreatePost` | "Post in Perch: coffee first, then code." | Siri confirms first, reading the text and who can see it, then "Posted." | the post, in the app |
| `GetLatestPost` | "What did Ana last post on Perch?" | "Ana posted 2 hours ago: Back from the lake." | words from the post |
| `FindPeople` | "Find astronomy accounts on Perch." | "I found 3: Astronomy Pictures, Night Sky and Star Notes." | a real account's name |
| `GetFollowerCount` | "How many followers do I have on Perch?" | "You have 1,204 followers." | the count |

```json
{
  "tools": [
    {
      "name": "GetUnreadNotifications",
      "title": "Get Unread Notifications",
      "description": "Says how many unread notifications the person has and who the latest ones are from.",
      "parameters": []
    },
    {
      "name": "GetUnreadMessages",
      "title": "Get Unread Messages",
      "description": "Says how many private conversations have unread messages and who they are with.",
      "parameters": []
    },
    {
      "name": "CreatePost",
      "title": "Create Post",
      "description": "Publishes a new text post from the person's account.",
      "parameters": [
        { "name": "text", "type": "string", "title": "Text", "description": "What the post says, word for word, like 'Coffee first, then code'." }
      ],
      "handWritten": true
    },
    {
      "name": "GetLatestPost",
      "title": "Get Latest Post",
      "description": "Says the newest post from one account and when it was posted.",
      "parameters": [
        { "name": "account", "type": "string", "title": "Account", "description": "Whose post, as a name or handle, like 'Ana'." }
      ]
    },
    {
      "name": "FindPeople",
      "title": "Find People",
      "description": "Names up to three accounts that match a topic or a name.",
      "parameters": [
        { "name": "query", "type": "string", "title": "Topic or Name", "description": "What to look for, like 'astronomy'." }
      ]
    },
    {
      "name": "GetFollowerCount",
      "title": "Get Follower Count",
      "description": "Says how many followers the person has.",
      "parameters": []
    }
  ]
}
```

## Watch out for

- **Who can see a post.** The default audience is often loaded from the server after launch, and falls back to public until then. The tool must load it first, and say it when it confirms.
- **Unread counts kept on the phone.** A badge count that push notifications add to stays at 0 when push is off. Prefer the server's count if the app has the call.
- **Reading the feed, or "like that post".** Too long to speak, or needs an id the person can't say.
- **Names.** Two accounts can share a name. A tool that takes one says which account it answered for, by its handle.
- **Private messages.** Siri may speak where others can hear. Say who wrote, and ask the owner before a tool reads out what they wrote.
