# MicrosoftMCP

Microsoft 365 MCP server with multiple mailboxes per user, written in Delphi.

MicrosoftMCP gives an MCP client (an AI assistant, an IDE, ...) access to mail, calendar, contacts, people, SharePoint and OneDrive of Microsoft 365. A user can work with several mailboxes: their own mailboxes of different Microsoft accounts and shared mailboxes. Each mailbox gets a short name that the tools take as their `mailbox` parameter.

Sign-in and the linked Microsoft accounts come from a central auth server built with [MCPAuth4D](https://github.com/GDKsoftware/MCPAuth4D). MicrosoftMCP runs no OAuth flow of its own: it asks the auth server whether a token is valid, and fetches Microsoft access tokens for the accounts the user linked there.

## Mailboxes and short names

Every tool except `list_accounts`, `list_mailboxes` and `mailbox_add` takes a required `mailbox` parameter: the short name of a mailbox.

- A user links one or more Microsoft accounts on the account page of the auth server. `list_accounts` shows them. Only work or school accounts (Microsoft Entra ID) can be linked; personal Microsoft accounts (Outlook.com, Hotmail, Live) are not supported, because the auth server signs in through the `organizations` endpoint. A tenant that restricts user consent needs an administrator to grant consent to the app first.
- `mailbox_add` gives a mailbox a short name (`^[a-z0-9][a-z0-9-]{0,31}$`, unique per user). It is either the own mailbox of a linked account, or a shared mailbox (an address) that the account has FullAccess to. The own mailbox of an account is usually added once per account, for example `work` and `private` for the mailboxes of two tenants.
- The address of a shared mailbox must be an e-mail address in ASCII (`name@example.com`, at most 254 characters); anything else is refused before a request goes to Microsoft Graph. A display name is one line of at most 100 characters.
- `list_mailboxes` lists the short names, their display names and kind, and marks mailboxes whose account was unlinked or needs to be reconnected. `mailbox_rename` and `mailbox_remove` manage them. Removing a mailbox only removes the short name; nothing in Microsoft 365 changes.
- An unknown short name gives an error that lists the short names the user has. A short name of another user is unknown, never the mail of that user.
- The user comes from the validated token, never from a parameter.
- A shared mailbox needs FullAccess in Exchange and the user must have consented to the `.Shared` scopes. A Graph 403 produces a message that names both.
- Calendar, contacts, people, SharePoint and OneDrive tools use the account behind the mailbox. Several tenants work side by side, one per linked account.

## Tools

Tools marked with `*` need confirmation. The server writes a summary of what the call does and carries it out only after an approval of that summary. How the approval is given depends on the client:

- A client that can show a question to its user (it sends the `elicitation` capability with the request) gets the summary as a question with one checkbox, `confirm`. Only an answer that accepts with `confirm` checked carries the call out. A decline, a closed question, an unchecked box or an answer the server cannot read carries nothing out, and the result says so. A `confirmation_token` among the arguments is ignored for such a client.
- Any other client gets the summary and a `confirmation_token` as the result of the first call; the same call with that token carries it out.

Either way an approval works once, for one user, one tool and the same arguments, and expires after ten minutes. The summary names the mailbox and the recipients, and quotes the text that goes out (the body of `mail_send`, the comment of `mail_forward` and `calendar_propose_time`, the description of an invitation); past 300 characters it shows the start and the full length. Read-only tools are annotated as such; tools that delete or reach other people are annotated destructive and open-world.

| Area | Tools |
|------|-------|
| Mailboxes | `list_accounts`, `list_mailboxes`, `mailbox_add`*, `mailbox_rename`, `mailbox_remove`* |
| Mail | `mail_search`, `mail_list`, `mail_read`, `mail_list_folders`, `mail_list_attachments`, `mail_get_attachment`, `mail_get_signature`, `mail_create_draft`, `mail_update_draft`, `mail_create_reply_draft`, `mail_create_forward_draft`, `mail_delete_draft`*, `mail_send_draft`*, `mail_send`*, `mail_forward`*, `mail_move`, `mail_mark_read`, `mail_delete`* |
| Calendar | `calendar_list`, `calendar_search`, `calendar_get`, `calendar_create`*, `calendar_update`*, `calendar_delete`*, `calendar_respond`*, `calendar_respond_many`*, `calendar_propose_time`*, `calendar_availability` |
| Contacts | `contacts_search`, `contacts_get`, `contacts_create`, `contacts_update`*, `contacts_delete`* |
| People | `people_search`, `people_relevant` |
| SharePoint | `sharepoint_search_sites`, `sharepoint_list_files`, `sharepoint_search_files`, `sharepoint_read_file`, `sharepoint_list_pages`, `sharepoint_read_page` |
| OneDrive | `onedrive_list`, `onedrive_read`, `onedrive_upload`*, `onedrive_create_folder`, `onedrive_move`*, `onedrive_delete`* |

Some of the marked tools only need confirmation in the case that changes something for other people or loses something:

- `calendar_create` and `calendar_update` when the event has attendees, because then invitations or updates reach other people.
- `calendar_respond` and `calendar_respond_many` when the answer is sent to the organizer (`send_response` true), and when an invitation is declined without sending. Accepting or tentatively accepting with `send_response` false is carried out on the first call.
- `mailbox_add` for a shared mailbox. The own mailbox of a linked account is added on the first call.
- `contacts_update` when the e-mail address of the contact changes. The summary names the contact, the address it has and the address it gets.
- `onedrive_upload` when `overwrite` is true and a file exists at the path. The summary names the file, its size and when it was last modified. An upload to a free path is carried out on the first call.

With `send_response` false `calendar_respond` and `calendar_respond_many` only record the answer in the calendar; use that for an invitation whose organizer requested no response, because Microsoft refuses a sent answer then. A comment only goes with a sent answer. `calendar_respond_many` answers up to 50 invitations in one call, records by default and asks one confirmation for all events; it reports the result per event.

`calendar_search` reads every event of the period it searches, so one call covers at most 366 days; search a longer period in several calls.

One answer holds one piece of a long text: the body of `mail_read` and `calendar_get`, the HTML of `sharepoint_read_page` and `mail_get_signature`, the notes of `contacts_get`, and the text of a file read with `onedrive_read` or `sharepoint_read_file`. A piece is 64 KB (65,536 bytes of UTF-8) unless the call or the server says otherwise, and never more than 1 MB (1,048,576 bytes). The default is smaller than the upper bound because an answer has to fit in the context of the client that asked for it; a client with room to spare asks for more. A longer text is read in pieces:

- These tools take an optional `offset`, a byte position in the text; 0 or no `offset` reads from the start.
- They take an optional `max_length`, the most bytes of the text in one answer, from 1 to 1,048,576. Without `max_length`, or with 0, the piece is as large as `MICROSOFTMCP_DEFAULT_MAX_LENGTH` says. A value outside the range is refused with an error. A character larger than `max_length` still comes whole, so an answer with `truncated` true always holds text.
- Their answers carry `truncated`, `full_size` and `next_offset`. When `truncated` is true, call the tool again with `offset` set to `next_offset` and repeat until `truncated` is false. `full_size` is the size of the complete text in bytes; `next_offset` equals `full_size` when nothing follows.
- A piece starts and ends between two characters, so the pieces read one after the other are exactly the text. HTML can be divided inside a tag or an element.
- An `offset` that is negative, past the end of the text or inside a character is refused with an error; an `offset` equal to `full_size` gives an empty text. A file that comes back as an embedded resource comes whole: it takes no `offset`, `max_length` does not apply to it, and its `truncated`, `full_size` and `next_offset` are false and 0.
- The server keeps nothing between two calls: every call reads the complete text from Microsoft Graph and returns the piece at `offset`. When the text changes between two calls, the pieces are pieces of different versions and may not join up. A different `full_size` than in the earlier answer shows that; read again from offset 0 then.

## Requirements

- Delphi 12.2 or newer. Developed and tested with Delphi 13 on Win64 and Linux64.
- Git submodules in `lib/`: [Delphi-MCP-Server](https://github.com/GDKsoftware/Delphi-MCP-Server), [MCPAuth4D](https://github.com/GDKsoftware/MCPAuth4D), [Microsoft365-4D](https://github.com/GDKsoftware/Microsoft365-4D), [Spring4D](https://bitbucket.org/sglienke/spring4d) and [TaurusTLS](https://github.com/JPeterMugaas/TaurusTLS).
- A running MCPAuth4D auth server with this server in its resource registry.
- OpenSSL 3 (`libcrypto-3-x64.dll` and `libssl-3-x64.dll` next to the executable on Windows, `libcrypto.so.3` and `libssl.so.3` on Linux). With the `postgres` store also libpq (`libpq.dll` on the PATH on Windows, `libpq.so.5` on Linux).

Clone with submodules:

```
git clone --recurse-submodules https://github.com/GDKsoftware/MicrosoftMCP.git
```

or, in an existing clone, `git submodule update --init`. The nested submodules of `lib/mcpauth4d` are not needed.

## Configuration

| Variable | Required / default | Meaning |
|----------|--------------------|---------|
| `MICROSOFTMCP_RESOURCE_URI` | required | The public URI of the MCP endpoint, for example `https://mcp.example.com/microsoft/mcp`. Must match the `resource` of this server in the registry of the auth server. |
| `MICROSOFTMCP_AUTH_ISSUER` | required | The public base URL of the auth server (its `MCPAUTH_ISSUER`). A trailing `/` is removed. |
| `MICROSOFTMCP_AUTH_INTERNAL_URL` | `http://127.0.0.1:8101` | The internal listener of the auth server. |
| `MICROSOFTMCP_SERVICE_ID` | required | The `service_id` of this server in the registry. |
| `MICROSOFTMCP_SERVICE_SECRET` | required | The service secret whose hash is in the registry. |
| `MICROSOFTMCP_PORT` | `8090` | The port of the MCP endpoint. It listens on `127.0.0.1` only; a reverse proxy publishes it. |
| `MICROSOFTMCP_STORE` | `memory` | `memory` (everything is lost on restart; for development) or `postgres`. |
| `MICROSOFTMCP_DB` | required with `postgres` | FireDAC connection string, for example `DriverID=PG;Server=127.0.0.1;Port=5432;Database=microsoftmcp;User_Name=microsoftmcp;Password=...`. |
| `MICROSOFTMCP_MIGRATIONS` | `<exe folder>/migrations` | Folder that holds `postgres/NNNN_*.sql`. A build started from `bin/<platform>/<config>` finds the `migrations/` folder of the repository. |
| `MICROSOFTMCP_REQUEST_STATE_KEY` | optional | Signing secret for the `requestState` of the MCP library, which carries a confirmation question to the client and back. You can leave it empty: the program then generates a random key per process. |
| `MICROSOFTMCP_DEFAULT_MAX_LENGTH` | `65536` | Bytes of a long text in one tool answer when the call passes no `max_length`, from `1` to `1048576`. See the pieces of a long text under Tools. |

A configuration error stops the program at startup with a message that names the variable, never its value.

With `postgres` the program applies the migrations at startup and records them in the table `microsoftmcp_schema_version`.

## Hooking up to an MCPAuth4D auth server

MicrosoftMCP needs an auth server built with MCPAuth4D, with the Microsoft provider configured (an Entra multi-tenant app registration whose redirect URI is `<issuer>/callback/microsoft`). Add this server to the resource registry of the auth server and restart it:

```json
{
  "resources": [
    {
      "resource": "https://m365.example.com/mcp",
      "name": "Microsoft 365",
      "service_id": "microsoftmcp",
      "service_secret_sha256": "<output of MCPAuthServer --hash-secret>",
      "providers": [
        {
          "provider": "microsoft",
          "scopes": [
            "email", "User.Read",
            "Mail.ReadWrite", "Mail.ReadWrite.Shared", "Mail.Send", "Mail.Send.Shared", "MailboxSettings.ReadWrite",
            "Calendars.ReadWrite", "Calendars.ReadWrite.Shared",
            "Contacts.ReadWrite", "Contacts.ReadWrite.Shared",
            "People.Read", "Files.ReadWrite.All", "Sites.ReadWrite.All"
          ]
        }
      ]
    }
  ]
}
```

- `resource` is the value of `MICROSOFTMCP_RESOURCE_URI`, `service_id` of `MICROSOFTMCP_SERVICE_ID`. The auth server adds `openid`, `profile` and `offline_access` itself.
- Generate the service secret, for example with `openssl rand -base64 32`, keep the secret in `MICROSOFTMCP_SERVICE_SECRET` and put only its hash in the registry.
- Grant the scopes in the Entra app registration as delegated Microsoft Graph permissions. Tenants that restrict user consent need an admin to grant consent.
- When this server gets a scope that existing accounts have not granted yet, those accounts show "Reconnect" on the account page until the user reconnects them. `list_mailboxes` marks the affected mailboxes.

## Running locally

Run an auth server with an `http://` resource URI and `MCPAUTH_ALLOW_HTTP_RESOURCES=1` (see the MCPAuth4D README), then start this server with the memory store:

```
MICROSOFTMCP_RESOURCE_URI=http://127.0.0.1:8090/mcp
MICROSOFTMCP_AUTH_ISSUER=http://127.0.0.1:8100
MICROSOFTMCP_SERVICE_ID=microsoftmcp
MICROSOFTMCP_SERVICE_SECRET=<the secret behind the registry hash>
MICROSOFTMCP_STORE=memory
```

The memory store loses all mailboxes on restart. Pending confirmations always live in memory. Point an MCP client at `http://127.0.0.1:8090/mcp`; it is sent to the auth server to sign in.

For production with systemd and nginx see [deploy/README.md](deploy/README.md).

## Running

```
powershell -File build/build.ps1 -Project Source/MicrosoftMcp.dpr -Platform Linux64 -Config Release
```

The executable lands in `bin/<platform>/<config>`. It runs until Ctrl+C (Windows) or SIGINT/SIGTERM (Linux).

Quick checks against a running server:

```
curl -s -D - -o /dev/null -X POST http://127.0.0.1:8090/mcp                          # 401, WWW-Authenticate with resource_metadata
curl -s http://127.0.0.1:8090/.well-known/oauth-protected-resource/<path of the resource URI>   # authorization_servers = the issuer
```

## Building and testing

```
powershell -File build/test.ps1                     # Win64
powershell -File build/test.ps1 -Platform Linux64   # Linux64, runs inside WSL
```

- `build/env.ps1` holds the default toolchain paths. Override them in `build/env.local.ps1` (ignored by git); see `build/env.local.example.ps1`.
- The build fails on any hint or warning in the code of this repository.
- The tests use fake Graph transports and fake linked accounts: they need no Microsoft account. The FireDAC mailbox store tests need PostgreSQL and run only when `MICROSOFTMCP_TEST_PG` is set; `build/docker-compose.yml` starts a suitable database and the header of `build/test.ps1` has the details. Run the tests with and without it, on Win64 and on Linux64.
- On Win64 the build copies OpenSSL next to the executable from `OPENSSL_DIR` or a known install folder.

## Operating system dependencies

| Library | Windows | Linux |
|---------|---------|-------|
| OpenSSL 3 | `libcrypto-3-x64.dll`, `libssl-3-x64.dll` next to the executable (the build copies them from `OPENSSL_DIR` or a known install folder) | `libssl3` (`libcrypto.so.3`, `libssl.so.3`) |
| libpq (only with `MICROSOFTMCP_STORE=postgres`) | `libpq.dll` on the PATH | `libpq5` |
| libcurl | not needed | `libcurl4` |

On Debian or Ubuntu: `sudo apt-get install -y libssl3 libcurl4 libpq5`.

## Security notes

- Mail, calendar and file content, subjects, addresses and tokens are never written to the log. One exception: when Microsoft Graph refuses a request, the log gets its status, error code, request-id and the error text of Graph, shortened to 300 characters. That text explains the cause, such as an organizer that requested no response, and can in rare cases quote part of the request. The client only gets the status and the error code.
- The tools marked with `*` go through the confirmation described above: sending mail, deleting a message, a draft, an event, a contact or a file, replacing, moving or renaming a file, changing the e-mail address of a contact, adding a shared mailbox, removing a mailbox, and calendar actions that reach other people or decline an invitation. An approval cannot be reused, used for other arguments, by another user or after it expired; a rejected attempt does not carry out the action.
- With a client that sends the `elicitation` capability the summary goes to the user as a question, and the assistant cannot approve by passing a token. The server still depends on the client: it cannot see whether the client showed the question to a person or answered it itself. With any other client both calls come from the client, so the confirmation guards against a mistaken call and is not proof that a person approved; use a client that asks the user before it calls a tool. Mail, invitations, file names and pages are written by other people and can hold text that steers an assistant.
- A pending confirmation lives in the memory of the process that asked. The approval must reach the same process; after a restart, or on another instance, it does not count and the call starts over.
- The other changing tools act on the first call. Among them: `mail_update_draft` changes the recipients and text of a draft, `contacts_update` changes the other fields of a contact, `mailbox_rename` gives a mailbox another short name, and `calendar_respond` and `calendar_respond_many` with `send_response` false record an accepted or tentative answer.
- `mail_move` refuses the well-known folders `deleteditems` and `recoverableitems*` and points to `mail_delete`, which asks for confirmation. A folder id that happens to be the Deleted Items folder is not recognised and is still accepted, so a move by folder id can delete a message without confirmation.
- Graph errors are translated into messages that say what to do (reconnect the account, grant FullAccess, retry later).
- Users are authenticated only through the auth server: every request needs a token issued for this server's resource URI. Microsoft refresh tokens stay in the auth server; this server only handles short-lived access tokens.
- The endpoint listens on `127.0.0.1`. Publish it through a reverse proxy with TLS, and expose nothing but `/mcp` and the protected-resource metadata.
- Revoking a token at the auth server can take up to a minute to reach this server, because positive introspection results are cached for that long.

## License

MIT, see [LICENSE](LICENSE).
