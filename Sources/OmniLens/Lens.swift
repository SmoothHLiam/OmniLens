import Foundation

/// A sub-app powered by yay: a local web app inside yay's folder that OmniLens starts and shows.
/// To add one, add an entry to `Lens.all`; the homepage and sidebar list them in this order.
struct Lens: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let symbol: String  // SF Symbol for the sidebar
    let tagline: String
    let summary: String
    let brain: String
    let privacy: String
    let script: String  // path inside yay's folder
    let port: Int
    let tools: [Tool]

    struct Tool: Hashable, Sendable {
        let name: String
        let detail: String
    }

    var url: URL { URL(string: "http://127.0.0.1:\(port)/")! }
}

extension Lens {
    static let triangulum = Lens(
        id: "triangulum",
        name: "Triangulum",
        symbol: "triangle",
        tagline: "Six quick tools for words, ideas and everyday problems.",
        summary: "Type a line, get an answer in seconds. Triangulum runs on Puck, yay's fastest brain, and looks things up on the web when a tool needs facts.",
        brain: "Puck · LFM2.5 8B-A1B · about 180 tokens a second, the fastest of yay's eight brains",
        privacy: "Puck thinks on this Mac. The quote, word, tool fetcher and fact check tools search the web, which sends the search query to Exa.",
        script: "triangulum/triangulum.py",
        port: 8765,
        tools: [
            Tool(name: "Special quotes from Puck", detail: "Say what you're doing. A coin flip picks a real quote found on the web, with its source, or one Puck makes up and signs."),
            Tool(name: "Next step", detail: "Say what you're stuck on and get three tiny next steps, the first doable right now."),
            Tool(name: "Word triangle", detail: "One word in: its origin from a web search with a link, its denotation and its connotation."),
            Tool(name: "Name it", detail: "Describe a project or app and get five names, each with what it means."),
            Tool(name: "Tool fetcher", detail: "Describe a problem and get three to five tools from a web search, each with a reason and a link to its own site."),
            Tool(name: "Fact check", detail: "Paste a claim and get a verdict judged only from web search results, with a source."),
        ]
    )

    static let kepler = Lens(
        id: "kepler",
        name: "Kepler",
        symbol: "scope",
        tagline: "Four tools for understanding a picture, a topic or your own reasoning.",
        summary: "Show it a screenshot, diagram, chart or photo, or name a topic, and Kepler explains it step by step, teaches it from what you already know, quizzes you or checks your working. It runs on Somnium, yay's teacher brain, which reads images.",
        brain: "Somnium · Gemma 4 12B · about 30 tokens a second, reads images",
        privacy: "Somnium thinks on this Mac and Kepler does no web search, so nothing you type or upload leaves this Mac.",
        script: "kepler/kepler.py",
        port: 8766,
        tools: [
            Tool(name: "Explain this picture", detail: "Choose or drop a png, jpg, gif or webp image under 10 MB, ask an optional question, and get a step-by-step explanation in plain words."),
            Tool(name: "Teach me", detail: "Say a topic and what you already know. Get a short lesson that builds from there, with one analogy and one question to check you understood."),
            Tool(name: "Quiz me", detail: "Name a topic and get three questions, each answer hidden until you open it."),
            Tool(name: "Check my reasoning", detail: "Paste a problem and your answer. Somnium says whether it's right, where the reasoning went wrong and why, with the correct working."),
        ]
    )

    static let all = [triangulum, kepler]
}
