import Foundation

struct DailyQuote: Equatable, Sendable {
    let text: String
    let author: String
    let isGita: Bool
}

/// Curated serious life & discipline quotes including verses from the Bhagavad Gita.
/// Rotates deterministically once per calendar day.
enum DailyQuotes {
    static let all: [DailyQuote] = [
        // Bhagavad Gita
        DailyQuote(text: "You have the right to perform your duty, but never to the fruits of your actions.", author: "Bhagavad Gita 2.47", isGita: true),
        DailyQuote(text: "A person is made by their belief. As they believe, so they become.", author: "Bhagavad Gita 17.3", isGita: true),
        DailyQuote(text: "The mind acts like an enemy for those who do not control it, and like a friend for those who do.", author: "Bhagavad Gita 6.6", isGita: true),
        DailyQuote(text: "Perform your duty with an even mind, abandoning attachment to success and failure.", author: "Bhagavad Gita 2.48", isGita: true),
        DailyQuote(text: "Change is the law of the universe. What you consider loss today may be your strength tomorrow.", author: "Bhagavad Gita", isGita: true),
        DailyQuote(text: "Reshape yourself through the power of your will; never let yourself be degraded by self-doubt.", author: "Bhagavad Gita 6.5", isGita: true),
        DailyQuote(text: "There is neither this world, nor the world beyond, nor happiness for the one who doubts.", author: "Bhagavad Gita 4.40", isGita: true),
        DailyQuote(text: "Set your heart upon your work, but never on its reward.", author: "Bhagavad Gita 2.47", isGita: true),
        DailyQuote(text: "One who sees inaction in action, and action in inaction, is wise among mortals.", author: "Bhagavad Gita 4.18", isGita: true),
        DailyQuote(text: "The steadfast mind remains unshaken in sorrow and unattached in joy.", author: "Bhagavad Gita 2.56", isGita: true),
        DailyQuote(text: "When meditation is mastered, the mind is unwavering like the flame of a lamp in a windless place.", author: "Bhagavad Gita 6.19", isGita: true),
        DailyQuote(text: "It is better to live your own destiny imperfectly than to live an imitation of someone else's life with perfection.", author: "Bhagavad Gita 3.35", isGita: true),
        DailyQuote(text: "Quiet the restless mind through steady practice and detachment.", author: "Bhagavad Gita 6.35", isGita: true),
        DailyQuote(text: "Strength lies in calmness, not in noise. Move forward with discipline and clarity.", author: "Bhagavad Gita", isGita: true),

        // Timeless Life & Discipline
        DailyQuote(text: "You have power over your mind — not outside events. Realize this, and you will find strength.", author: "Marcus Aurelius", isGita: false),
        DailyQuote(text: "We suffer more often in imagination than in reality.", author: "Seneca", isGita: false),
        DailyQuote(text: "No man is free who is not master of himself.", author: "Epictetus", isGita: false),
        DailyQuote(text: "Arise, awake, and stop not until the goal is reached.", author: "Swami Vivekananda", isGita: false),
        DailyQuote(text: "Take up one idea. Make that one idea your life — think of it, dream of it, live on that idea.", author: "Swami Vivekananda", isGita: false),
        DailyQuote(text: "First say to yourself what you would be; and then do what you have to do.", author: "Epictetus", isGita: false),
        DailyQuote(text: "Waste no more time arguing about what a good person should be. Be one.", author: "Marcus Aurelius", isGita: false),
        DailyQuote(text: "The impediment to action advances action. What stands in the way becomes the way.", author: "Marcus Aurelius", isGita: false),
        DailyQuote(text: "He who has a why to live can bear almost any how.", author: "Friedrich Nietzsche", isGita: false),
        DailyQuote(text: "A journey of a thousand miles begins with a single step.", author: "Lao Tzu", isGita: false),
        DailyQuote(text: "Knowing others is intelligence; knowing yourself is true wisdom.", author: "Lao Tzu", isGita: false),
        DailyQuote(text: "It is not the mountain we conquer, but ourselves.", author: "Edmund Hillary", isGita: false),
        DailyQuote(text: "Discipline is the bridge between goals and accomplishment.", author: "Jim Rohn", isGita: false),
        DailyQuote(text: "Luck is what happens when preparation meets opportunity.", author: "Seneca", isGita: false),
        DailyQuote(text: "You become what you repeatedly do. Excellence, then, is not an act, but a habit.", author: "Will Durant", isGita: false),
        DailyQuote(text: "Do not pray for an easy life; pray for the strength to endure a difficult one.", author: "Bruce Lee", isGita: false),
        DailyQuote(text: "Between stimulus and response there is a space. In that space is our power to choose.", author: "Viktor Frankl", isGita: false),
        DailyQuote(text: "Difficulties strengthen the mind, as labor does the body.", author: "Seneca", isGita: false),
        DailyQuote(text: "Silence is the sleep that nourishes wisdom.", author: "Francis Bacon", isGita: false),
        DailyQuote(text: "Be tolerant with others and strict with yourself.", author: "Marcus Aurelius", isGita: false),
        DailyQuote(text: "Strength does not come from winning. Your struggles develop your strengths.", author: "Arnold Schwarzenegger", isGita: false),
        DailyQuote(text: "The only true wisdom is in knowing you know nothing.", author: "Socrates", isGita: false)
    ]

    static func today(for date: Date = .now, offset: Int = 0, calendar: Calendar = .current) -> DailyQuote {
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: date) ?? 0
        let year = calendar.component(.year, from: date)
        let index = abs(dayOfYear + year * 7 + offset) % all.count
        return all[index]
    }
}
