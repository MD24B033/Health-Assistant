// Static content: the daily routine (ported from the iOS app's RoutineCatalog),
// daily habits, the guide, and the mind-tool prompts. Plain data, so it can be
// edited without touching any logic. Weekdays use JS numbering: 0 = Sunday.

'use strict';

const DAYS = {
  everyDay: [0, 1, 2, 3, 4, 5, 6],
  hardDays: [1, 3, 5],
  easyDays: [2, 4, 6],
  sunday: [0],
  notHardDays: [0, 2, 4, 6],
};

const KIND_ICON = {
  wake: '🌅', training: '🏃', hygiene: '💧', meal: '🍽️', study: '📖', rest: '☕', sleep: '🌙',
};

function item(id, h, m, dur, title, detail, kind, days = 'everyDay') {
  return { id, start: h * 60 + m, dur, title, detail, kind, days: DAYS[days] };
}

const CATALOG = {
  routineDefaults: { planStart: '2026-11-22', planDays: 10, targetHours: 90 },

  items: [
    item('wake', 5, 30, 10, 'Wake up', '500 ml water, then outdoor light. No phone in bed.', 'wake'),
    item('sprints', 5, 40, 60, 'Sprints and jumps', '10 min warm-up and drills, 4 build-ups, 6–8 × 30 m all-out with 2 min rest, 3 × 5 broad jumps, 3 × 5 pogo hops, 10 min easy jog, 10 min stretch.', 'training', 'hardDays'),
    item('cardio', 5, 40, 50, 'Easy cardio and mobility', '35 min jog or brisk walk at a pace where you can still talk, then 15 min hips, hamstrings and upper-back mobility.', 'training', 'easyDays'),
    item('sunday-walk', 5, 40, 50, 'Walk and long stretch', '30 min walk, 20 min full-body stretch. Recovery day.', 'training', 'sunday'),
    item('bath', 6, 40, 25, 'Bath and morning skincare', 'Gentle cleanser, moisturiser, sunscreen SPF 50. Ketoconazole shampoo on Mon and Thu.', 'hygiene'),
    item('breakfast', 7, 5, 25, 'Breakfast', 'Idli or dosa with eggs. Protein first.', 'meal'),
    item('b1', 7, 30, 90, 'Block 1', 'Hardest subject, new material.', 'study'),
    item('b2', 9, 15, 90, 'Block 2', 'Same subject or the next hardest. Tea at the 9:00 break.', 'study'),
    item('snack-am', 10, 45, 15, 'Snack', '30 g peanuts and a boiled egg.', 'meal'),
    item('b3', 11, 0, 90, 'Block 3', 'Problems and worked examples.', 'study'),
    item('lunch', 12, 30, 40, 'Lunch', 'Mini meals with a guava, amla or orange. No rice refill.', 'meal'),
    item('nap', 13, 10, 20, 'Power nap', '20 minutes, alarm set.', 'rest'),
    item('b4', 13, 30, 90, 'Block 4', 'Second subject. Test yourself before re-reading.', 'study'),
    item('tea-pm', 15, 0, 15, 'Break, last tea', 'No caffeine after this.', 'rest'),
    item('b5', 15, 15, 90, 'Block 5', 'Previous-year papers against a timer.', 'study'),
    item('gym', 16, 45, 45, 'Gym: strength', 'Dumbbell full-body session A or B. See Guide.', 'training', 'hardDays'),
    item('walk-pm', 16, 45, 30, 'Snack and 20-minute walk', 'Sundal or roasted chana with buttermilk.', 'meal', 'notHardDays'),
    item('b6', 17, 30, 90, 'Block 6', 'Mixed practice across subjects.', 'study'),
    item('dinner', 19, 0, 40, 'Dinner and 10-minute walk', 'Chapati with chicken, fish, egg, chana or dal.', 'meal'),
    item('b7', 19, 40, 90, 'Block 7', 'Weak topics and your doubts list.', 'study'),
    item('recall', 21, 10, 20, 'Night recall', 'Blank page: write everything from today, then check gaps.', 'study'),
    item('skincare-pm', 21, 30, 30, 'Night skincare, phone out of the room', "Cleanse, wait 20 min, tretinoin on its nights, moisturiser. Write tomorrow's Block 1 goal.", 'hygiene'),
    item('sleep', 22, 0, 450, 'Lights out', '7½ hours to 05:30.', 'sleep'),
  ],

  habits: [
    { id: 'habit.water', title: '3 L water', detail: 'A 1 L bottle refilled three times.' },
    { id: 'habit.protein', title: 'Protein at every meal', detail: 'Eggs, chicken, fish, chana or dal.' },
    { id: 'habit.nofried', title: 'Nothing deep-fried', detail: 'No vada, bajji, parotta, puffs or chicken 65.' },
    { id: 'habit.sunscreen', title: 'Sunscreen on', detail: 'SPF 50 every morning, more so on tretinoin.' },
    { id: 'habit.urges', title: 'Urge plan held', detail: 'Phone out of the bedroom, blocker on, urges met with a walk or 20 push-ups.' },
    { id: 'habit.people', title: 'Real conversation', detail: 'At least one proper talk with someone, in person or on a call.' },
    { id: 'habit.outside', title: 'Daylight outside', detail: '10+ minutes of outdoor light, ideally in the morning.' },
  ],

  guide: [
    { title: 'Gym A (Mon, Fri), 45 min', points: [
      'Goblet or dumbbell front squat 4 × 6',
      'Dumbbell Romanian deadlift 3 × 8',
      'Dumbbell bench or floor press 4 × 6',
      'One-arm dumbbell row 3 × 8 each side',
      'Rest 2 min on the first two lifts. When every set hits the top of the range, go heavier.',
    ] },
    { title: 'Gym B (Wed), 45 min', points: [
      'Bulgarian split squat 3 × 6 each leg',
      'Dumbbell push press 4 × 5, driven fast from the legs',
      'Pull-ups or band rows 3 × as many as you can',
      'Single-leg Romanian deadlift 3 × 8 each leg',
      'Plank 3 × 40 s',
    ] },
    { title: 'Acceleration and explosiveness', points: [
      'Sprint all-out for 30 m, then rest fully. Tired sprints train you to be slow.',
      'Start from a 3-point or falling start, low body angle, short powerful first steps.',
      'Jumps before lifting, never when exhausted: broad jumps and pogo hops.',
      'Getting stronger in the squat and Romanian deadlift directly feeds acceleration.',
      'Losing fat improves sprint speed more than any drill: less mass to move.',
    ] },
    { title: 'Height', points: [
      'At 20, growth plates are usually closed or closing, so sprints and hanging will not add bone length.',
      'What you can gain: 1–2 cm of standing height from posture (upper-back and hip-flexor mobility, strong glutes) and sleep.',
      'If you want a definite answer, a doctor can order a hand and wrist X-ray for bone age.',
    ] },
    { title: 'Fat loss and hormones (174 cm, 78 kg)', points: [
      'Aim for 0.5 kg a week: mini meals instead of full meals, no fried food, protein at every meal.',
      'Protein target about 110–125 g; eggs, chicken, fish, chana and dal are the cheap sources.',
      "Testosterone is mostly protected by sleep (7½ h), strength training, losing excess fat and sunlight. Skip 'test booster' supplements.",
      'Weigh yourself on the same morning each week, after the toilet, before food.',
    ] },
    { title: 'Tretinoin, used without wrecking your skin', points: [
      'It is a prescription retinoid in India (for example Retino-A 0.025%). Get a dermatologist to confirm it suits your acne first.',
      'Start at 0.025%. Weeks 1–2: 2 nights a week. Weeks 3–4: 3 nights. Then alternate nights if your skin is calm.',
      'Wash, pat dry and wait 20 minutes. Use a pea-sized amount for the whole face, keeping away from eyes, nostrils and lips.',
      'If it stings or peels, put moisturiser on first and tretinoin over it.',
      'Same night: no scrubs, acids, benzoyl peroxide or vitamin C. Use those in the morning or not at all.',
      'A purge in weeks 2–8 is normal and cannot be fully avoided; a slow start keeps it mild. Results take 8–12 weeks.',
      'Sunscreen SPF 50 every morning is non-negotiable. Never use tretinoin in the groin.',
      'Gentler alternative to start with: adapalene 0.1% gel, available without the same strength.',
    ] },
    { title: 'Finding root causes', points: [
      'Blood tests to ask for: CBC, ferritin, vitamin D, vitamin B12, fasting insulin with glucose, and morning (8–10 am) total testosterone. TSH is already normal.',
      "Hair fall: low ferritin, low vitamin D or B12, last summer's raised TSH, exam stress, or pattern hair loss (temples and crown, family history). A dermatologist's scalp check separates these.",
      "Dandruff: usually seborrhoeic dermatitis from Malassezia yeast. Ketoconazole 2% shampoo twice a week, lathered 5 minutes. Don't leave oil on the scalp.",
      'Acne: hormones, high-sugar food and skim milk, sweat and friction, picking. Itchy identical bumps on the forehead or chest may be fungal instead.',
      "Groin darkening: friction and sweat from tight underwear, fungal infection (itchy, ring-shaped edge, common in Chennai's humidity), or acanthosis nigricans (velvety dark folds at neck or armpits, a sign of insulin resistance). Avoid steroid mix creams sold over the counter.",
      'Masturbation does not cause hair fall, acne or low testosterone. It matters only when it eats sleep or study time.',
    ] },
    { title: 'Urge control', points: [
      'Phone and laptop out of the bedroom from 21:30. Porn blocked at DNS or with an app blocker.',
      'Notice the trigger: late night, boredom, a stuck study block, scrolling.',
      'When an urge hits: stand up, leave the room, 20 push-ups or cold water on the face, then the next small task.',
      'Track it in the daily habits, without punishing a slip; the trend over 10 days is what counts.',
    ] },
    { title: 'Daydream loops', points: [
      'Catch it and name it: "I am daydreaming again." No judgement, just noticing.',
      'Ask what the scenario is about: admiration, love, success, freedom? That is a real need.',
      'Turn it into one small real step for this week (use a WOOP in the Mind tab).',
      'Know your triggers (music, pacing, lying in bed) and change the setting when you notice one.',
      'Aim for less time and closer to reality, not a total ban; bans usually backfire.',
    ] },
    { title: 'Perfectionism, ego and rumination', points: [
      'Decide what "done" looks like before you start: 80% and submit.',
      'Time-box tasks and stop when the time is up.',
      'Do one deliberately imperfect thing a day: send the message without rereading it five times.',
      'When anger or ego flares, wait before replying.',
      'Worry time: postpone worrying to a fixed 15 minutes a day.',
      'Ask: "What would I say to a friend in this situation?"',
    ] },
  ],

  // Thinking patterns a thought record can be tagged with.
  patterns: [
    { id: 'rumination', label: 'Rumination / replaying' },
    { id: 'perfectionism', label: 'Perfectionism / should' },
    { id: 'allornothing', label: 'All-or-nothing' },
    { id: 'mindreading', label: 'Mind-reading' },
    { id: 'catastrophising', label: 'Catastrophising' },
    { id: 'jealousy', label: 'Jealousy / possessiveness' },
    { id: 'ego', label: 'Ego / feeling disrespected' },
    { id: 'daydream', label: 'Escape daydream' },
    { id: 'selfcritic', label: 'Harsh self-criticism' },
  ],

  // Quick counters shown on the Today screen. Logged per day on the check-in.
  counters: [
    { id: 'daydreams', label: 'Daydream loop caught', icon: '💭' },
    { id: 'ruminations', label: 'Rumination caught', icon: '🔁' },
    { id: 'urgesResisted', label: 'Urge resisted', icon: '🛡️' },
    { id: 'angerPauses', label: 'Paused before reacting', icon: '⏸️' },
  ],
};

function itemsForDate(date) {
  const wd = date.getDay();
  return CATALOG.items.filter((i) => i.days.includes(wd));
}
