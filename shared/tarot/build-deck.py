#!/usr/bin/env python3
"""Builds the 78-card tarot deck used by tarot readings in chat.

Run: python3 shared/tarot/build-deck.py
Writes shared/tarot/deck.json and copies it to the two places astrologers draw from:
  astrologer_app/assets/tarot_deck.json and astrologer-portal/src/data/tarotDeck.json.
Users' apps and the website do not need it: a shared reading carries each card's
name and meaning inside the (encrypted) chat message.

Card names are the traditional tarot names; keywords and meanings are written for
GrahVarta.
"""
import json, os, shutil

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# (name, numeral, keywords, upright, reversed)
MAJOR = [
 ("The Fool", "0", "Beginnings, trust, freedom",
  "A fresh start is calling. Step forward with an open heart; you do not need every answer before you begin. Curiosity and faith will carry you further than careful planning right now.",
  "Recklessness or fear is distorting the leap. Either you are rushing in without looking, or holding back from a beginning you truly want. Pause, check the ground, then move."),
 ("The Magician", "I", "Willpower, skill, manifestation",
  "Everything you need is already in your hands. Focus your intention and act; your words and effort can turn an idea into something real. This is a time to take initiative.",
  "Talent is being scattered or misused. Watch for self-doubt, manipulation, or plans that look good but lack follow-through. Reconnect with what you actually want before acting."),
 ("The High Priestess", "II", "Intuition, mystery, inner knowing",
  "The answer is quieter than you expect. Listen to your intuition, dreams and gut feelings; not everything needs to be said out loud yet. Patience reveals what is hidden.",
  "You are ignoring your inner voice or hiding things from yourself. Secrets or confusion may surround the matter. Take time alone to hear what you already know."),
 ("The Empress", "III", "Abundance, nurturing, growth",
  "A fertile, generous period. Care, creativity and comfort help things grow, whether a relationship, a family matter or a project. Allow yourself to receive as well as give.",
  "Growth is blocked by neglect or over-giving. You may be smothering others or ignoring your own needs. Restore balance by caring for yourself first."),
 ("The Emperor", "IV", "Structure, authority, stability",
  "Order and discipline bring results. Set clear rules, take responsibility and lead calmly. A steady, practical approach or a protective figure supports you now.",
  "Control has become rigid, or structure is missing altogether. Watch for power struggles, stubbornness or a domineering person. Firmness works best with fairness."),
 ("The Hierophant", "V", "Tradition, guidance, values",
  "Established paths, rituals and wise teachers serve you well. Seek counsel from someone experienced, and honour the traditions and commitments that matter to you.",
  "Old rules no longer fit. You may feel pressure to conform, or be ready to find your own way. Question advice that does not match your values."),
 ("The Lovers", "VI", "Love, union, choices",
  "A meaningful bond or an important choice of the heart. Harmony comes when your actions match your values. Partnerships formed now can run deep.",
  "Imbalance or misalignment in a relationship, or a choice made for the wrong reasons. Honest communication and self-respect are needed before commitment."),
 ("The Chariot", "VII", "Determination, victory, control",
  "Drive and focus win the day. Pull conflicting forces in one direction and you will move forward fast. Success comes through confidence and self-discipline.",
  "Direction is lost or force is replacing focus. Obstacles, delays or inner conflict slow progress. Regain control of yourself before trying to steer events."),
 ("Strength", "VIII", "Courage, patience, compassion",
  "Quiet courage is your power. Gentle persistence and self-control achieve more than force. Face fears and difficult people with calm confidence.",
  "Self-doubt, anger or low energy is weakening you. Be kind to yourself and rebuild confidence slowly; avoid reacting from frustration."),
 ("The Hermit", "IX", "Reflection, solitude, wisdom",
  "Step back and look within. Time alone, study or spiritual practice will light the next step. Guidance may come from a wise mentor.",
  "Isolation has turned into loneliness or avoidance. Too much withdrawal is keeping help away. Reconnect with people who care about you."),
 ("Wheel of Fortune", "X", "Cycles, change, destiny",
  "A turning point. Circumstances are shifting, often in your favour. Accept that life moves in cycles and stay ready for opportunity.",
  "A run of bad luck or resistance to change. Delays are temporary; focus on what you can control and let the wheel keep turning."),
 ("Justice", "XI", "Fairness, truth, cause and effect",
  "Truth and fairness prevail. Decisions, agreements or legal matters will be judged on merit. Act with integrity; what you give comes back.",
  "Unfairness, dishonesty or avoiding accountability. Check documents and motives carefully, and take responsibility for your part."),
 ("The Hanged Man", "XII", "Pause, surrender, new perspective",
  "A pause is needed. Let go of forcing an outcome and look at the situation from a different angle. Waiting now leads to insight.",
  "Stalling, indecision or sacrifice without purpose. Stop waiting for permission; either accept the pause fully or make the change."),
 ("Death", "XIII", "Endings, transformation, release",
  "A chapter is closing so a new one can begin. This is rarely literal; it signals deep change. Release what is finished with gratitude.",
  "Holding on to what has already ended. Fear of change is keeping you stuck. Letting go will bring relief."),
 ("Temperance", "XIV", "Balance, moderation, healing",
  "Patience and balance heal. Blend opposites, take the middle path and allow things the time they need. Steady effort brings harmony.",
  "Excess, impatience or imbalance in habits or relationships. Slow down and restore moderation before pushing ahead."),
 ("The Devil", "XV", "Attachment, temptation, bondage",
  "Look at what binds you: a habit, a fear, a relationship or material desire. Awareness of the chain is the first step to removing it.",
  "Release and freedom. You are ready to break an unhealthy pattern or leave a situation that held you back. Keep the momentum."),
 ("The Tower", "XVI", "Sudden change, upheaval, revelation",
  "An unexpected shake-up clears away false foundations. It may feel disruptive, but it reveals the truth and makes space to rebuild stronger.",
  "Avoiding a necessary change, or a crisis that has passed with lessons to absorb. Do not rebuild exactly what fell."),
 ("The Star", "XVII", "Hope, renewal, inspiration",
  "Hope returns after difficulty. Healing, calm and faith in the future guide you. Your wishes are supported; keep your heart open.",
  "Discouragement or loss of faith. Reconnect with small sources of joy and inspiration; the light has not gone out."),
 ("The Moon", "XVIII", "Uncertainty, illusion, intuition",
  "Things are not fully clear. Fears and imagination may exaggerate the picture. Trust intuition, but verify facts before deciding.",
  "Confusion lifts and truth surfaces. Fears lose their hold and hidden matters come to light. Clarity is returning."),
 ("The Sun", "XIX", "Joy, success, vitality",
  "Warmth, success and happiness. Confidence and openness attract good results in family, health and work. A positive outcome is near.",
  "Joy is delayed or dimmed by doubt. Success is still available but may be smaller or slower; keep a hopeful outlook."),
 ("Judgement", "XX", "Awakening, reckoning, renewal",
  "A moment of awakening and honest review. Learn from the past, forgive, and answer a calling that has been waiting for you.",
  "Self-criticism or refusing to learn from experience. Release guilt; a fair look at the past frees you to move on."),
 ("The World", "XXI", "Completion, fulfilment, wholeness",
  "A cycle completes successfully. Celebrate what you have achieved; travel, recognition or a sense of wholeness may arrive.",
  "Something is nearly finished but loose ends remain. Complete what is pending before starting the next chapter."),
]

SUITS = {
 "wands": ("Wands", "Fire", "energy, ambition and action"),
 "cups": ("Cups", "Water", "emotions, love and relationships"),
 "swords": ("Swords", "Air", "thoughts, conflict and decisions"),
 "pentacles": ("Pentacles", "Earth", "money, work and the material world"),
}

# per suit: 14 entries (Ace..Ten, Page, Knight, Queen, King): (keywords, upright, reversed)
MINOR = {
 "wands": [
  ("Inspiration, new venture, spark", "A spark of inspiration or a new opportunity arrives. Act on the idea while the energy is high.", "Delays or lack of motivation; the idea needs a clearer plan before it can catch fire."),
  ("Planning, decisions, future vision", "You stand at a crossroads with the world in your hands. Plan boldly and decide where to go next.", "Fear of the unknown keeps you in your comfort zone. Make a decision rather than waiting."),
  ("Expansion, foresight, progress", "Early efforts are paying off and new horizons open. Look ahead; opportunities may come from far away.", "Obstacles or delays in expansion. Re-check plans and be patient with slow returns."),
  ("Celebration, home, harmony", "A happy milestone, homecoming or celebration. Stability and joy in family or community.", "Tension at home or a celebration postponed. Small adjustments restore harmony."),
  ("Competition, conflict, rivalry", "Competing views or minor conflicts. Healthy competition sharpens you; avoid needless arguments.", "Avoiding conflict or tiring disputes. Look for common ground and cooperation."),
  ("Victory, recognition, confidence", "Success and public recognition. Your efforts are noticed; walk forward with confidence.", "Recognition delayed or ego getting in the way. Stay humble and keep working."),
  ("Perseverance, defence, standing firm", "Hold your ground. You may face challenges, but you have the advantage if you stay firm.", "Feeling overwhelmed or giving up too early. Choose which battles really matter."),
  ("Speed, movement, news", "Things move quickly: messages, travel or swift progress. Act fast while the momentum lasts.", "Delays, frustration or hasty decisions. Slow down and check details."),
  ("Resilience, persistence, last stand", "You are tired but close to the finish. Keep going; your resilience will see you through.", "Exhaustion or defensiveness. Accept help and rest before pushing further."),
  ("Burden, responsibility, overload", "You are carrying too much. Success has brought responsibilities; consider what to delegate.", "Releasing burdens or burning out. Put down what is not yours to carry."),
  ("Enthusiasm, exploration, news", "Exciting news or a fresh, adventurous interest. Approach it with curiosity.", "Scattered energy or unreliable news. Focus before you commit."),
  ("Action, adventure, passion", "Bold, passionate action and adventure. Move forward with energy, but keep your direction.", "Impulsiveness or frustration. Think before charging ahead."),
  ("Confidence, warmth, determination", "A confident, warm and determined approach wins people over. Lead with charisma.", "Insecurity or demanding behaviour. Rebuild confidence from within."),
  ("Vision, leadership, entrepreneurship", "Visionary leadership. Take charge of your goals and inspire others to follow.", "Impulsive or overbearing leadership. Listen to others before deciding."),
 ],
 "cups": [
  ("New love, compassion, emotional start", "A new emotional beginning: love, friendship or a renewed sense of joy. Open your heart.", "Emotional blocks or unexpressed feelings. Care for your own heart first."),
  ("Partnership, attraction, union", "A strong mutual connection or partnership. Understanding flows both ways.", "Imbalance or misunderstanding in a relationship. Talk openly to reconnect."),
  ("Friendship, celebration, community", "Celebration with friends and loved ones. Support and shared happiness.", "Overindulgence or gossip in a social circle. Choose your company wisely."),
  ("Apathy, contemplation, missed offers", "You feel withdrawn and may overlook what is offered. Reflect, but do not miss good opportunities.", "Renewed interest and motivation. You are ready to accept what is offered."),
  ("Loss, regret, disappointment", "Focusing on what was lost. Grieve honestly, then notice what still remains for you.", "Acceptance and moving on. Forgiveness helps you heal."),
  ("Nostalgia, innocence, memories", "Happy memories, childhood or an old friend returning. Kindness and simple joys.", "Living in the past. Bring the lesson forward and look ahead."),
  ("Choices, fantasy, illusion", "Many options, not all real. Separate wishful thinking from practical choices.", "Clarity on what you truly want. Decide and commit."),
  ("Walking away, seeking more", "Leaving behind what no longer fulfils you to search for deeper meaning.", "Fear of leaving, or drifting without purpose. Be clear about why you go or stay."),
  ("Contentment, wishes fulfilled", "Satisfaction and a wish coming true. Enjoy what you have achieved.", "Material happiness without inner contentment. Look at what truly satisfies you."),
  ("Harmony, family, happiness", "Emotional fulfilment and happy family life. Love and peace at home.", "Disharmony or unrealistic expectations at home. Communicate and reconnect."),
  ("Creative message, intuition, offer", "A sweet message, creative idea or emotional offer. Be open and playful.", "Emotional immaturity or a mixed message. Read feelings carefully."),
  ("Romance, charm, invitation", "A romantic proposal or heartfelt invitation. Follow your heart with grace.", "Moodiness or unrealistic romance. Check that words match actions."),
  ("Empathy, care, emotional security", "Compassion and emotional wisdom. Nurture others and trust your intuition.", "Emotional overwhelm or dependence. Set gentle boundaries."),
  ("Emotional balance, diplomacy, calm", "Calm emotional control and kindness. Handle difficult feelings with maturity.", "Suppressed emotions or moodiness. Acknowledge feelings instead of hiding them."),
 ],
 "swords": [
  ("Clarity, truth, breakthrough", "A breakthrough in thinking. The truth becomes clear; decide with a sharp mind.", "Confusion or harsh words. Think before you speak."),
  ("Stalemate, difficult choice", "Avoiding a hard decision keeps you stuck. Look at the facts with open eyes.", "Information arrives that breaks the stalemate. Make the choice."),
  ("Heartbreak, sorrow, painful truth", "Painful words or a hurtful truth. Let yourself feel it; healing follows.", "Recovery from heartbreak. Release the pain and forgive."),
  ("Rest, recovery, reflection", "Rest and recharge. Step back from conflict to recover your strength.", "Restlessness or burnout. You need real rest before resuming."),
  ("Conflict, defeat, hollow victory", "Winning at any cost may cost too much. Choose peace over pride.", "Making amends after conflict. Reconciliation is possible."),
  ("Transition, moving on, travel", "Moving towards calmer waters. Leave difficulties behind; a journey may help.", "Resistance to moving on or unfinished business. Address it first."),
  ("Strategy, secrecy, cunning", "Act strategically, but watch for deception, including self-deception.", "Coming clean or a plan exposed. Honesty serves you now."),
  ("Restriction, self-limiting beliefs", "You feel trapped, but much of the trap is in the mind. Small steps free you.", "Release from restriction. New perspective opens the way out."),
  ("Anxiety, worry, sleepless nights", "Worry and overthinking feel overwhelming. Share your fears; they lose power when spoken.", "Hope returns as anxiety eases. Seek support and rest."),
  ("Ending, rock bottom, release", "A painful ending, but the worst is over. From here, things can only improve.", "Recovery and survival. Rise slowly and learn from the experience."),
  ("Curiosity, new ideas, vigilance", "Curiosity and new ideas. Ask questions and stay alert.", "Gossip or hasty words. Think before sharing."),
  ("Ambition, fast action, drive", "Quick, determined action toward a goal. Speak and act decisively.", "Recklessness or aggression. Slow down and consider others."),
  ("Independence, clear judgement", "Clear-headed honesty and independence. Set boundaries and speak plainly.", "Coldness or bitterness. Balance logic with compassion."),
  ("Intellect, authority, truth", "Wise, fair judgement and clear thinking. Seek expert advice or give it.", "Misused authority or harsh judgement. Be fair and transparent."),
 ],
 "pentacles": [
  ("New opportunity, prosperity, manifestation", "A new financial or material opportunity: a job, investment or offer. Nurture it carefully.", "A lost or delayed opportunity. Plan finances before committing."),
  ("Balance, adaptability, priorities", "Juggling responsibilities with flexibility. Keep your priorities balanced.", "Overwhelm or financial disorganisation. Simplify and prioritise."),
  ("Teamwork, skill, collaboration", "Skilled work and collaboration bring results. Your effort is recognised.", "Lack of teamwork or poor quality. Clarify roles and standards."),
  ("Security, saving, control", "Financial security through saving and careful control. Protect what you have.", "Greed or fear of loss. Generosity and trust bring more than holding tight."),
  ("Hardship, insecurity, need", "A difficult financial or health period. Do not be too proud to ask for help.", "Recovery from hardship. Help and improvement are arriving."),
  ("Generosity, giving, receiving", "Giving and receiving help fairly. Charity, support or a fair deal.", "Strings attached or one-sided giving. Look at the balance of give and take."),
  ("Patience, long-term view, investment", "Results take time. Assess progress and keep investing patiently.", "Impatience or poor returns. Rethink where you put your effort."),
  ("Diligence, mastery, hard work", "Steady, skilled work builds mastery. Focus on improving your craft.", "Perfectionism or lack of focus. Balance work quality and wellbeing."),
  ("Abundance, independence, luxury", "Financial independence and enjoyment of your achievements. You have earned it.", "Over-spending or dependence. Build your own security."),
  ("Wealth, family, legacy", "Long-term wealth, family support and lasting legacy. Stability across generations.", "Family disputes over money or financial setbacks. Plan for the long term."),
  ("Ambition, study, new skills", "A practical new beginning: study, training or a job offer. Learn diligently.", "Lack of progress or procrastination. Commit to the plan."),
  ("Reliability, routine, steady progress", "Slow, steady and reliable effort achieves your goal. Stay consistent.", "Boredom or stagnation. Adjust the routine to regain motivation."),
  ("Practicality, nurturing, comfort", "Practical care and financial good sense. Create comfort for yourself and family.", "Work-life imbalance or financial worry. Care for yourself too."),
  ("Wealth, success, security", "Material success and secure leadership. Your discipline pays off.", "Materialism or stubbornness. Remember what money is for."),
 ],
}
RANKS = ["Ace", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Page", "Knight", "Queen", "King"]
SHORT = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "P", "Kn", "Q", "K"]

def slug(s):
    return "".join(c if c.isalnum() else "-" for c in s.lower()).strip("-").replace("--", "-")

deck = []
for i, (name, numeral, kw, up, rev) in enumerate(MAJOR):
    deck.append({"id": slug(name.replace("The ", "")), "name": name, "arcana": "major", "suit": None,
                 "num": numeral, "keywords": kw, "upright": up, "reversed": rev})
for suit, rows in MINOR.items():
    label, element, theme = SUITS[suit]
    assert len(rows) == 14, suit
    for r, (kw, up, rev) in enumerate(rows):
        deck.append({"id": f"{slug(RANKS[r])}-of-{suit}", "name": f"{RANKS[r]} of {label}", "arcana": "minor",
                     "suit": suit, "num": SHORT[r], "keywords": kw,
                     "theme": f"{label} ({element}): {theme}", "upright": up, "reversed": rev})
assert len(deck) == 78 and len({c["id"] for c in deck}) == 78

out = os.path.join(ROOT, "shared", "tarot", "deck.json")
with open(out, "w", encoding="utf-8") as f:
    json.dump(deck, f, ensure_ascii=False, indent=1)
    f.write("\n")
for dest in ["astrologer_app/assets/tarot_deck.json", "flutter_app/assets/tarot_deck.json", "astrologer-portal/src/data/tarotDeck.json"]:
    p = os.path.join(ROOT, dest)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    shutil.copyfile(out, p)
print(f"{len(deck)} cards -> {out} (+ 2 copies)")
