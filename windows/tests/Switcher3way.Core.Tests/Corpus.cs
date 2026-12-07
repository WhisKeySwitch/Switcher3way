namespace Switcher3way.Core.Tests;

/// <summary>
/// Natural prose in both languages, at the word lengths and frequencies people actually write.
/// Shared so every measurement in this suite is scored against the same text.
/// </summary>
internal static class PrecisionRecallCorpus
{
    public const string Uk = @"
        Сьогодні я хочу написати кілька речень українською мовою, щоб перевірити, як програма
        поводиться зі звичайним текстом. Коли я друкую швидко, то часто помиляюся, і це нормально,
        адже ніхто не пише без помилок. Важливо, щоб програма не намагалася виправити те, що
        виправляти не треба. Наприклад, якщо я пропущу одну літеру в слові, то це просто описка,
        а не інша розкладка клавіатури. Ми з колегами обговорювали це питання і дійшли висновку,
        що краще залишити слово без змін, ніж перетворити його на щось незрозуміле. Я дуже люблю
        свою роботу, але іноді вона забирає надто багато часу. Треба знайти баланс між роботою
        та відпочинком. Завтра буде новий день, і все вийде добре.
        Мене звати Олена, і я працюю редакторкою в невеликому видавництві на околиці міста.
        Щодня я читаю десятки сторінок чужого тексту, виправляю помилки, звіряю цитати та
        пишу короткі листи авторам. Робота мені подобається, хоча буває важко зосередитися,
        коли за вікном шумить дорога. Мій ноутбук уже старий, клавіатура трохи заїдає, тому
        літери іноді подвоюються або зникають зовсім. Через це я часто перечитую написане.
        Учора ввечері ми з подругою ходили до театру. Вистава була довга, але дуже цікава,
        і ми потім довго обговорювали її на зупинці, чекаючи автобус. Дорогою додому пішов
        дощ, і я згадала, що парасолька залишилася на роботі. Довелося бігти під деревами.
        Наступного тижня планую взяти кілька вихідних і поїхати до батьків у село. Там тихо,
        пахне яблуками, а вранці чути півнів. Мама завжди пече пиріг, коли я приїжджаю, і
        каже, що я схудла. Батько показує город і розповідає, як цього року вродила картопля.
        Я люблю ці поїздки, бо вони нагадують мені про дитинство, коли все здавалося простим.
        Останнім часом багато думаю про те, як швидко минає час. Здається, ще недавно я
        закінчувала університет, а вже минуло десять років. Друзі виїхали по різних
        містах і країнах, ми бачимося рідко, здебільшого пишемо одне одному повідомлення.
        Але коли зустрічаємося, розмова починається так, ніби ми не розлучалися ні на день.
        Треба буде написати сестрі, вона давно не озивалася. Може, зателефоную їй увечері,
        якщо не буде пізно. У неї маленька дитина, тому вона рідко має вільну хвилину.
        Взимку ми хотіли поїхати в гори, але квитки виявилися надто дорогими, і ми залишилися
        вдома. Натомість гуляли парком, пили гарячий чай і дивилися старі фільми. Це теж було
        добре, хоча зовсім не так, як планувалося. Іноді найкращі дні виходять випадково.";

    /// <summary>
    /// Russian prose of the same kind and size as <see cref="Uk"/>, added in December 2026 for
    /// openspec/changes/guard-sibling-layout-typos. Until then nothing in this suite measured a
    /// Russian writer: every uk/ru number was Ukrainian typed on one layout or the other. Written
    /// without ё, which the test key map does not carry (and which most people do not type).
    /// </summary>
    public const string Ru = @"
        Сегодня я хочу написать несколько предложений на русском языке, чтобы проверить, как
        программа ведет себя с обычным текстом. Когда я печатаю быстро, то часто ошибаюсь, и это
        нормально, потому что никто не пишет без ошибок. Важно, чтобы программа не пыталась
        исправить то, что исправлять не нужно. Например, если я пропущу одну букву в слове, то это
        просто опечатка, а не другая раскладка клавиатуры. Мы с коллегами обсуждали этот вопрос и
        пришли к выводу, что лучше оставить слово без изменений, чем превратить его во что-то
        непонятное. Я очень люблю свою работу, но иногда она отнимает слишком много времени.
        Нужно найти равновесие между работой и отдыхом. Завтра будет новый день, и все получится.
        Меня зовут Сергей, я работаю инженером в небольшой компании на окраине города. Каждый
        день я читаю десятки страниц чужих отчетов, исправляю ошибки, сверяю цифры и пишу
        короткие письма заказчикам. Работа мне нравится, хотя бывает трудно сосредоточиться,
        когда за окном шумит дорога. Мой ноутбук уже старый, клавиатура немного заедает, поэтому
        буквы иногда удваиваются или исчезают совсем. Из-за этого я часто перечитываю написанное.
        Вчера вечером мы с друзьями ходили в кино. Фильм был длинный, но очень интересный, и мы
        потом долго обсуждали его на остановке, ожидая автобус. По дороге домой пошел дождь, и я
        вспомнил, что зонт остался на работе. Пришлось бежать под деревьями, и я все равно промок.
        На следующей неделе собираюсь взять несколько выходных и поехать к родителям в деревню.
        Там тихо, пахнет яблоками, а утром слышно петухов. Мама всегда печет пирог, когда я
        приезжаю, и говорит, что я похудел. Отец показывает огород и рассказывает, какой в этом
        году вырос урожай. Я люблю эти поездки, потому что они напоминают мне о детстве, когда все
        казалось простым и понятным, а лето было бесконечным.
        В последнее время много думаю о том, как быстро проходит время. Кажется, еще недавно я
        заканчивал университет, а уже прошло десять лет. Друзья разъехались по разным городам и
        странам, мы видимся редко, чаще всего пишем друг другу сообщения. Но когда встречаемся,
        разговор начинается так, будто мы не расставались ни на день.
        Нужно будет написать брату, он давно не объявлялся. Может быть, позвоню ему вечером, если
        не будет поздно. У него маленький сын, поэтому свободная минута выпадает редко.
        Зимой мы хотели поехать в горы, но билеты оказались слишком дорогими, и мы остались дома.
        Зато гуляли по парку, пили горячий чай и смотрели старые фильмы. Это тоже было хорошо,
        хотя совсем не так, как планировалось. Иногда самые лучшие дни получаются случайно.
        Летом мы обычно ездим на озеро. Вода там чистая и холодная, а вокруг растут высокие сосны.
        Дети целый день купаются, строят замки из песка и ловят рыбу с мостков. Вечером мы
        разжигаем костер, жарим хлеб и рассказываем страшные истории. Эти вечера я вспоминаю
        потом всю зиму, когда за окном темно и сыро, а до отпуска еще далеко.";

    public const string En = @"
        I want to write a few sentences in English so the app can be checked against ordinary text
        as well. When I type quickly I make mistakes, and that is fine, because nobody writes
        without them. What matters is that the tool does not try to fix what is not broken. If I
        drop a letter from a word, that is a typo and not a different keyboard layout. We talked
        about this with my colleagues and agreed it is better to leave a word alone than to turn
        it into something nobody can read. I like my job a lot, but it takes too much time. There
        has to be a balance between work and rest, and tomorrow will be a better day.
        My name is Helen and I work as an editor at a small publishing house near the edge of
        town. Every day I read dozens of pages of somebody else's writing, correct mistakes,
        check quotations and write short letters to authors. I enjoy the work, although it can
        be hard to concentrate when the road outside is noisy. My computer is old and the
        keyboard sticks a little, so letters sometimes double up or vanish altogether, which
        means I reread everything I write far more often than I would like to admit.
        Last night a friend and I went to the theatre. The play was long but very interesting,
        and afterwards we stood at the bus stop talking about it for ages. It started raining
        on the way home and I remembered that my umbrella was still at the office.
        Next week I plan to take a few days off and visit my parents in the village. It is
        quiet there, the air smells of apples, and you can hear the roosters in the morning.
        My mother always bakes a pie when I arrive and tells me that I have lost weight.
        Lately I have been thinking about how quickly time passes. It feels like I finished
        university only recently, and yet ten years have gone by. Friends have scattered to
        different cities and countries, we rarely meet, and mostly we send each other messages.
        But when we do meet, the conversation starts as though we had never been apart at all.";
}
