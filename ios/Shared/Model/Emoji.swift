import Foundation

/// Emoji-tastaturet: kategorier i samme rækkefølge som iOS og en lille dansk søgning ("Beskriv en emoji").
enum EmojiData {
    struct Category: Equatable {
        var id: String
        var symbol: String        // SF Symbol i kategorilinjen
        var emojis: [String]
    }

    private static func list(_ s: String) -> [String] {
        s.split(separator: " ").map(String.init)
    }

    static let categories: [Category] = [
        Category(id: "smileys", symbol: "face.smiling", emojis: list("""
        😀 😃 😄 😁 😆 😅 🤣 😂 🙂 🙃 🫠 😉 😊 😇 🥰 😍 🤩 😘 😗 ☺️ 😚 😙 🥲 😋 😛 😜 🤪 😝 🤑 🤗 🤭 🫢 🫣 🤫 🤔 🫡 \
        🤐 🤨 😐 😑 😶 🫥 😏 😒 🙄 😬 😮‍💨 🤥 🫨 😌 😔 😪 🤤 😴 😷 🤒 🤕 🤢 🤮 🤧 🥵 🥶 🥴 😵 😵‍💫 🤯 🤠 🥳 🥸 😎 🤓 🧐 \
        😕 🫤 😟 🙁 ☹️ 😮 😯 😲 😳 🥺 🥹 😦 😧 😨 😰 😥 😢 😭 😱 😖 😣 😞 😓 😩 😫 🥱 😤 😡 😠 🤬 😈 👿 💀 ☠️ 💩 🤡 \
        👹 👺 👻 👽 👾 🤖 😺 😸 😹 😻 😼 😽 🙀 😿 😾 🙈 🙉 🙊 💋 💌 💘 💝 💖 💗 💓 💞 💕 💟 ❣️ 💔 ❤️‍🔥 ❤️‍🩹 ❤️ 🩷 🧡 💛 \
        💚 💙 🩵 💜 🤎 🖤 🩶 🤍 💯 💢 💥 💫 💦 💨 🕳️ 💬 💭 💤 👋 🤚 🖐️ ✋ 🖖 🫱 🫲 👌 🤌 🤏 ✌️ 🤞 🫰 🤟 🤘 🤙 👈 👉 \
        👆 🖕 👇 ☝️ 🫵 👍 👎 ✊ 👊 🤛 🤜 👏 🙌 🫶 👐 🤲 🤝 🙏 ✍️ 💅 🤳 💪 🦾 🦵 🦶 👂 👃 🧠 🫀 🫁 🦷 🦴 👀 👁️ 👅 👄 \
        👶 🧒 👦 👧 🧑 👱 👨 🧔 👩 🧓 👴 👵 🙍 🙎 🙅 🙆 💁 🙋 🧏 🙇 🤦 🤷 👮 🕵️ 💂 🥷 👷 🤴 👸 👳 👲 🧕 🤵 👰 🤰 🫄 \
        🤱 👼 🎅 🤶 🦸 🦹 🧙 🧚 🧛 🧜 🧝 🧞 🧟 💆 💇 🚶 🧍 🧎 🏃 💃 🕺 👯 🧖 🧗 🤺 🏇 ⛷️ 🏂 🏌️ 🏄 🚣 🏊 ⛹️ 🏋️ 🚴 🚵 \
        🤸 🤼 🤽 🤾 🤹 🧘 🛀 🛌 👭 👫 👬 💏 💑 👪 🗣️ 👤 👥 🫂 👣
        """)),
        Category(id: "nature", symbol: "pawprint", emojis: list("""
        🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐻‍❄️ 🐨 🐯 🦁 🐮 🐷 🐽 🐸 🐵 🙈 🐒 🐔 🐧 🐦 🐤 🐣 🐥 🦆 🦅 🦉 🦇 🐺 🐗 🐴 🦄 🐝 🪱 🐛 \
        🦋 🐌 🐞 🐜 🪰 🪲 🪳 🦟 🦗 🕷️ 🦂 🐢 🐍 🦎 🦖 🦕 🐙 🦑 🦐 🦞 🦀 🪼 🐡 🐠 🐟 🐬 🐳 🐋 🦈 🦭 🐊 🐅 🐆 🦓 🦍 🦧 \
        🦣 🐘 🦛 🦏 🐪 🐫 🦒 🦘 🦬 🐃 🐂 🐄 🐎 🐖 🐏 🐑 🦙 🐐 🦌 🐕 🐩 🦮 🐈 🐈‍⬛ 🪶 🐓 🦃 🦤 🦚 🦜 🦢 🦩 🕊️ 🐇 🦝 🦨 \
        🦡 🦫 🦦 🦥 🐁 🐀 🐿️ 🦔 🐾 🐉 🐲 🌵 🎄 🌲 🌳 🌴 🪵 🌱 🌿 ☘️ 🍀 🎍 🪴 🎋 🍃 🍂 🍁 🍄 🐚 🪨 🌾 💐 🌷 🌹 🥀 🪷 \
        🌺 🌸 🌼 🌻 🌞 🌝 🌛 🌜 🌚 🌕 🌖 🌗 🌘 🌑 🌒 🌓 🌔 🌙 🌎 🌍 🌏 🪐 💫 ⭐️ 🌟 ✨ ⚡️ ☄️ 💥 🔥 🌪️ 🌈 ☀️ 🌤️ ⛅️ 🌥️ \
        ☁️ 🌦️ 🌧️ ⛈️ 🌩️ 🌨️ ❄️ ☃️ ⛄️ 🌬️ 💨 💧 💦 🫧 ☔️ ☂️ 🌊 🌫️
        """)),
        Category(id: "food", symbol: "carrot", emojis: list("""
        🍏 🍎 🍐 🍊 🍋 🍌 🍉 🍇 🍓 🫐 🍈 🍒 🍑 🥭 🍍 🥥 🥝 🍅 🍆 🥑 🥦 🥬 🥒 🌶️ 🫑 🌽 🥕 🫒 🧄 🧅 🥔 🍠 🫘 🥐 🥯 🍞 \
        🥖 🥨 🧀 🥚 🍳 🧈 🥞 🧇 🥓 🥩 🍗 🍖 🦴 🌭 🍔 🍟 🍕 🫓 🥪 🥙 🧆 🌮 🌯 🫔 🥗 🥘 🫕 🥫 🍝 🍜 🍲 🍛 🍣 🍱 🥟 🦪 \
        🍤 🍙 🍚 🍘 🍥 🥠 🥮 🍢 🍡 🍧 🍨 🍦 🥧 🧁 🍰 🎂 🍮 🍭 🍬 🍫 🍿 🍩 🍪 🌰 🥜 🍯 🥛 🍼 🫖 ☕️ 🍵 🧃 🥤 🧋 🍶 🍺 \
        🍻 🥂 🍷 🥃 🍸 🍹 🧉 🍾 🧊 🥄 🍴 🍽️ 🥣 🥡 🥢 🧂
        """)),
        Category(id: "activity", symbol: "soccerball", emojis: list("""
        ⚽️ 🏀 🏈 ⚾️ 🥎 🎾 🏐 🏉 🥏 🎱 🪀 🏓 🏸 🏒 🏑 🥍 🏏 🪃 🥅 ⛳️ 🪁 🏹 🎣 🤿 🥊 🥋 🎽 🛹 🛼 🛷 ⛸️ 🥌 🎿 ⛷️ 🏂 🪂 \
        🏋️ 🤼 🤸 ⛹️ 🤺 🤾 🏌️ 🏇 🧘 🏄 🏊 🤽 🚣 🧗 🚵 🚴 🏆 🥇 🥈 🥉 🏅 🎖️ 🏵️ 🎗️ 🎫 🎟️ 🎪 🤹 🎭 🩰 🎨 🎬 🎤 🎧 🎼 🎹 \
        🥁 🪘 🎷 🎺 🪗 🎸 🪕 🎻 🪈 🎲 ♟️ 🎯 🎳 🎮 🎰 🧩 🃏 🀄️ 🎴
        """)),
        Category(id: "travel", symbol: "car", emojis: list("""
        🚗 🚕 🚙 🚌 🚎 🏎️ 🚓 🚑 🚒 🚐 🛻 🚚 🚛 🚜 🦯 🦽 🦼 🛴 🚲 🛵 🏍️ 🛺 🚨 🚔 🚍 🚘 🚖 🚡 🚠 🚟 🚃 🚋 🚞 🚝 🚄 🚅 \
        🚈 🚂 🚆 🚇 🚊 🚉 ✈️ 🛫 🛬 🛩️ 💺 🛰️ 🚀 🛸 🚁 🛶 ⛵️ 🚤 🛥️ 🛳️ ⛴️ 🚢 ⚓️ 🪝 ⛽️ 🚧 🚦 🚥 🚏 🗺️ 🗿 🗽 🗼 🏰 🏯 🏟️ \
        🎡 🎢 🎠 ⛲️ ⛱️ 🏖️ 🏝️ 🏜️ 🌋 ⛰️ 🏔️ 🗻 🏕️ ⛺️ 🛖 🏠 🏡 🏘️ 🏚️ 🏗️ 🏭 🏢 🏬 🏣 🏤 🏥 🏦 🏨 🏪 🏫 🏩 💒 🏛️ ⛪️ 🕌 🕍 \
        🛕 🕋 ⛩️ 🛤️ 🛣️ 🗾 🎑 🏞️ 🌅 🌄 🌠 🎇 🎆 🌇 🌆 🏙️ 🌃 🌌 🌉 🌁
        """)),
        Category(id: "objects", symbol: "lightbulb", emojis: list("""
        ⌚️ 📱 📲 💻 ⌨️ 🖥️ 🖨️ 🖱️ 🖲️ 🕹️ 🗜️ 💽 💾 💿 📀 📼 📷 📸 📹 🎥 📽️ 🎞️ 📞 ☎️ 📟 📠 📺 📻 🎙️ 🎚️ 🎛️ 🧭 ⏱️ ⏲️ ⏰ 🕰️ \
        ⌛️ ⏳ 📡 🔋 🪫 🔌 💡 🔦 🕯️ 🪔 🧯 🛢️ 💸 💵 💴 💶 💷 🪙 💰 💳 💎 ⚖️ 🪜 🧰 🪛 🔧 🔨 ⚒️ 🛠️ ⛏️ 🪚 🔩 ⚙️ 🪤 🧱 ⛓️ \
        🧲 🔫 💣 🧨 🪓 🔪 🗡️ ⚔️ 🛡️ 🚬 ⚰️ 🪦 ⚱️ 🏺 🔮 📿 🧿 🪬 💈 ⚗️ 🔭 🔬 🕳️ 🩹 🩺 🩻 🩼 💊 💉 🩸 🧬 🦠 🧫 🧪 🌡️ 🧹 \
        🪠 🧺 🧻 🚽 🚰 🚿 🛁 🛀 🧼 🪥 🪒 🧽 🪣 🧴 🛎️ 🔑 🗝️ 🚪 🪑 🛋️ 🛏️ 🛌 🧸 🪆 🖼️ 🪞 🪟 🛍️ 🛒 🎁 🎈 🎏 🎀 🪄 🪅 🎊 \
        🎉 🎎 🏮 🎐 🧧 ✉️ 📩 📨 📧 💌 📥 📤 📦 🏷️ 🪧 📪 📫 📬 📭 📮 📯 📜 📃 📄 📑 🧾 📊 📈 📉 🗒️ 🗓️ 📆 📅 🗑️ 📇 🗃️ \
        🗳️ 🗄️ 📋 📁 📂 🗂️ 🗞️ 📰 📓 📔 📒 📕 📗 📘 📙 📚 📖 🔖 🧷 🔗 📎 🖇️ 📐 📏 🧮 📌 📍 ✂️ 🖊️ 🖋️ ✒️ 🖌️ 🖍️ 📝 ✏️ 🔍 \
        🔎 🔏 🔐 🔒 🔓
        """)),
        Category(id: "symbols", symbol: "heart", emojis: list("""
        ❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 💔 ❣️ 💕 💞 💓 💗 💖 💘 💝 💟 ☮️ ✝️ ☪️ 🕉️ ☸️ ✡️ 🔯 🕎 ☯️ ☦️ 🛐 ⛎ ♈️ ♉️ ♊️ ♋️ ♌️ \
        ♍️ ♎️ ♏️ ♐️ ♑️ ♒️ ♓️ 🆔 ⚛️ 🉑 ☢️ ☣️ 📴 📳 🈶 🈚️ 🈸 🈺 🈷️ ✴️ 🆚 💮 🉐 ㊙️ ㊗️ 🈴 🈵 🈹 🈲 🅰️ 🅱️ 🆎 🆑 🅾️ 🆘 ❌ \
        ⭕️ 🛑 ⛔️ 📛 🚫 💯 💢 ♨️ 🚷 🚯 🚳 🚱 🔞 📵 🚭 ❗️ ❕ ❓ ❔ ‼️ ⁉️ 🔅 🔆 〽️ ⚠️ 🚸 🔱 ⚜️ 🔰 ♻️ ✅ 🈯️ 💹 ❇️ ✳️ ❎ \
        🌐 💠 Ⓜ️ 🌀 💤 🏧 🚾 ♿️ 🅿️ 🛗 🈳 🈂️ 🛂 🛃 🛄 🛅 🚹 🚺 🚼 ⚧️ 🚻 🚮 🎦 📶 🈁 🔣 ℹ️ 🔤 🔡 🔠 🆖 🆗 🆙 🆒 🆕 🆓 \
        0️⃣ 1️⃣ 2️⃣ 3️⃣ 4️⃣ 5️⃣ 6️⃣ 7️⃣ 8️⃣ 9️⃣ 🔟 🔢 #️⃣ *️⃣ ⏏️ ▶️ ⏸️ ⏯️ ⏹️ ⏺️ ⏭️ ⏮️ ⏩ ⏪ ⏫ ⏬ ◀️ 🔼 🔽 ➡️ ⬅️ ⬆️ ⬇️ ↗️ ↘️ ↙️ \
        ↖️ ↕️ ↔️ ↪️ ↩️ ⤴️ ⤵️ 🔀 🔁 🔂 🔄 🔃 🎵 🎶 ➕ ➖ ➗ ✖️ 🟰 ♾️ 💲 💱 ™️ ©️ ®️ 〰️ ➰ ➿ 🔚 🔙 🔛 🔝 🔜 ✔️ ☑️ 🔘 \
        🔴 🟠 🟡 🟢 🔵 🟣 ⚫️ ⚪️ 🟤 🔺 🔻 🔸 🔹 🔶 🔷 🔳 🔲 ▪️ ▫️ ◾️ ◽️ ◼️ ◻️ 🟥 🟧 🟨 🟩 🟦 🟪 ⬛️ ⬜️ 🟫 🔈 🔇 🔉 🔊 \
        🔔 🔕 📣 📢 💬 💭 🗯️ ♠️ ♣️ ♥️ ♦️ 🃏 🎴 🀄️ 🕐 🕑 🕒 🕓 🕔 🕕 🕖 🕗 🕘 🕙 🕚 🕛
        """)),
        Category(id: "flags", symbol: "flag", emojis: list("""
        🏳️ 🏴 🏁 🚩 🏳️‍🌈 🏳️‍⚧️ 🇩🇰 🇫🇴 🇬🇱 🇸🇪 🇳🇴 🇫🇮 🇮🇸 🇩🇪 🇬🇧 🇺🇸 🇫🇷 🇪🇸 🇮🇹 🇵🇹 🇳🇱 🇧🇪 🇨🇭 🇦🇹 🇵🇱 🇺🇦 🇬🇷 🇹🇷 🇮🇪 \
        🇨🇦 🇲🇽 🇧🇷 🇦🇷 🇯🇵 🇰🇷 🇨🇳 🇮🇳 🇹🇭 🇦🇺 🇳🇿 🇿🇦 🇪🇬 🇲🇦 🇪🇺 🇺🇳
        """)),
    ]

    /// Dansk søgning: emoji → nøgleord (små bogstaver). Kun de mest brugte.
    static let keywords: [String: String] = [
        "😀": "glad smil grin", "😂": "grin griner tårer sjov haha", "🤣": "griner sjov haha", "😊": "glad smil sød",
        "😍": "forelsket hjerteøjne elsker", "🥰": "forelsket kærlighed hjerter", "😘": "kys kysser", "😉": "blink",
        "😎": "sej solbriller cool", "🤩": "stjerneøjne wow", "🤔": "tænker hmm tanke", "🙄": "himler øjne",
        "😅": "puha sved", "😭": "græder ked trist", "😢": "ked trist tåre", "😡": "vred sur", "😠": "vred sur",
        "🥳": "fest fødselsdag", "😴": "sover træt", "🤯": "eksploderer wow chok", "😱": "chok skrig bange",
        "🥹": "rørt", "😇": "engel uskyldig", "🤗": "kram", "🤫": "hemmelig tys", "😬": "akavet", "🤪": "skør",
        "😋": "lækker mad", "🤮": "kaster op ad", "🤒": "syg", "👻": "spøgelse", "💀": "død kranie", "🤖": "robot",
        "💩": "lort", "🤡": "klovn", "🙈": "abe ser ikke", "❤️": "hjerte kærlighed elsker rød", "💔": "knust hjerte",
        "💛": "gul hjerte", "💙": "blå hjerte", "💚": "grøn hjerte", "🖤": "sort hjerte", "🤍": "hvid hjerte",
        "💯": "hundrede", "🔥": "ild brand hot", "✨": "stjerner glimmer magi", "⭐️": "stjerne", "🌟": "stjerne",
        "👍": "tommel op ok godt", "👎": "tommel ned dårlig", "👏": "klapper bravo", "🙏": "tak beder bøn",
        "💪": "stærk muskel", "👋": "hej vinker farvel", "👌": "ok perfekt", "✌️": "fred sejr", "🤞": "krydser fingre held",
        "🫶": "hjertehænder kærlighed", "👀": "øjne kigger", "🧠": "hjerne", "🎉": "fest tillykke", "🎂": "kage fødselsdag",
        "🎁": "gave", "🎈": "ballon", "🎄": "juletræ jul", "🎅": "julemand jul", "🐶": "hund", "🐱": "kat", "🐭": "mus",
        "🐰": "kanin", "🦊": "ræv", "🐻": "bjørn", "🐼": "panda", "🐯": "tiger", "🦁": "løve", "🐮": "ko", "🐷": "gris",
        "🐸": "frø", "🐵": "abe", "🐔": "høne", "🐧": "pingvin", "🐦": "fugl", "🦄": "enhjørning", "🐝": "bi",
        "🦋": "sommerfugl", "🐢": "skildpadde", "🐍": "slange", "🐙": "blæksprutte", "🐟": "fisk", "🐬": "delfin",
        "🐳": "hval", "🦈": "haj", "🐘": "elefant", "🦒": "giraf", "🐴": "hest", "🐎": "hest", "🌹": "rose blomst",
        "🌸": "blomst kirsebær", "🌻": "solsikke", "🌳": "træ", "🍀": "firkløver held", "🌞": "sol", "☀️": "sol",
        "🌙": "måne nat", "🌈": "regnbue", "❄️": "sne", "☃️": "snemand", "🌊": "bølge hav", "🍎": "æble", "🍌": "banan",
        "🍓": "jordbær", "🍉": "vandmelon", "🍕": "pizza", "🍔": "burger", "🍟": "pommes frites", "🌭": "pølse hotdog",
        "🍦": "is", "🍰": "kage", "🍫": "chokolade", "🍿": "popcorn", "☕️": "kaffe", "🍺": "øl", "🍻": "skål øl",
        "🍷": "vin", "🥂": "skål champagne", "⚽️": "fodbold bold", "🏀": "basketball", "🎾": "tennis", "🏆": "pokal vinder",
        "🥇": "guld medalje", "🎯": "mål", "🎮": "spil", "🎲": "terning", "🃏": "joker kort", "🎵": "musik node",
        "🎸": "guitar", "🎤": "mikrofon synge", "🚗": "bil", "🚲": "cykel", "✈️": "fly", "🚀": "raket", "🏠": "hus hjem",
        "📱": "telefon mobil", "💻": "computer", "📷": "kamera", "💡": "pære ide", "💰": "penge", "💸": "penge",
        "🔑": "nøgle", "🔮": "krystalkugle magi spå", "🪄": "tryllestav magi", "✅": "flueben ok", "❌": "kryds nej",
        "❓": "spørgsmål", "❗️": "udråb", "♠️": "spar kort", "♥️": "hjerter kort", "♦️": "ruder kort", "♣️": "klør kort",
        "🇩🇰": "danmark flag", "🏁": "flag mål",
    ]

    /// Emojis der passer til søgningen (start af et nøgleord). Tom søgning = ingen.
    static func search(_ q: String) -> [String] {
        let s = q.lowercased().trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return [] }
        var out: [String] = []
        for c in categories {
            for e in c.emojis where !out.contains(e) {
                guard let k = keywords[e] else { continue }
                if k.split(separator: " ").contains(where: { $0.hasPrefix(s) }) { out.append(e) }
            }
        }
        return out
    }
}
