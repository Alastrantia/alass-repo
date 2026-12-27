<img src="pictures/header.webp" width="100%" alt="">

# Parley

A chat app for the Claude API, made for iOS 6.

<p align="center">
<img src="pictures/answer.webp" width="240" alt="Claude writes an answer">
<img src="pictures/table.png" width="240" alt="An answer with a table">
<img src="pictures/photo.png" width="240" alt="A question about a photo">
</p>

## What it does

- Shows the answer while Claude writes it, with lists, tables and code in color.
- Searches the web and shows the sources of the answer.
- Answers questions about your photos.
- Shows the steps of long thoughts.
- Lets you select the model and the time to think, and shows the price.
- Finds words in all your chats. The chats are only on your phone.
- Continues an answer after you leave the app, and tells you when it is ready.
- Lets you change your last question, try an answer again, and copy or share it.
- Connects directly to Claude. No computer and no other server is necessary.

<p align="center">
<img src="pictures/search.png" width="240" alt="An answer with sources">
<img src="pictures/program.png" width="240" alt="Code in color">
<img src="pictures/model.png" width="240" alt="Select the model">
</p>

## Install

Use the alass repo in Cydia, or the .ipa file. See [INSTALL.md](../../INSTALL.md).

## Connect it to Claude

Parley needs an API key. The API is not free, but some Claude plans include credits for it.

1. **If you have a Max, Ultra or Team plan:** get the API credits of your plan. They are on claude.ai, in **Settings**, **Billing**.
2. **If you have a different plan or no plan:** buy credits on [platform.claude.com](https://platform.claude.com).
3. Make a key on platform.claude.com, in **API Keys**.
4. Open Parley and touch **Type the Key on a Computer**. The phone shows an address and a code.
5. Open the address on a computer in the same Wi-Fi. Type the key and the code there.

You can also type the key on the phone. It is long.

## Good to know

- Parley is not from Anthropic.
- The key is in the keychain of the phone. The app sends it only to `api.anthropic.com`.
- **Settings** shows how much you used this month. The number is an estimate. The correct number is on platform.claude.com.
- iOS 6 can stop an app approximately 10 minutes after you leave it. A very long answer can stop then. Touch **Try Again**.
