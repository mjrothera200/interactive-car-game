import Foundation

// Genre flows, part C: Literary Fiction, Drama, Comedy, Western. See GenreFlowLibrary.swift.
//
// These genres are quieter, so their flows are built around a person facing something, not a plot device. The same rule
// applies as everywhere: say plainly what is happening, who is who, what each person wants and what it costs.

extension GenreFlowLibrary {

    // MARK: Literary Fiction
    //
    // Literary stories here are gentle and hopeful (Matt, Dec 4): hard feelings are real, such as regret, an old rift, shyness or a
    // small loss, but there is no tragedy, cruelty or abuse, nobody dies or is badly hurt on the page, and each ending is in
    // understanding and warmth. The rule is stated once in the prompt (`MysteryFlowPromptText.lightEndingLine`).

    static let literaryFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .literaryReckoning, category: .literaryFiction, name: "A Reckoning",
            summary: "The hero faces something from the past they have avoided, and is freed by facing it.",
            description: "The hero has avoided something for years: a decision, a person, a regret, an old rift. The thing is a hurt feeling or a missed chance, never a death or an abuse. A present event forces them to face it. The story moves between what is happening now and what the hero remembers, always saying plainly which is which, and the hero's understanding changes as the past is told. The reader always knows what the hero is avoiding, why, and what each step of facing it costs. The ending is an honest act that mends something, and leaves the hero lighter.",
            bestFor: ["Psychological", "Experimental", "Stream-of-Consciousness", "Autofiction-inspired"],
            phases: [
                p("What Is Avoided", "Show the hero's present life and what they have been avoiding.",
                  "Show who the hero is, their daily life and the person or matter they keep away from. Say plainly what the avoided thing is, and what event now makes it impossible to avoid. State the central question as one connected line, as in your instructions."),
                p("The Summons", "Bring the avoided thing into the present with a person or an event.",
                  "A person, a letter, an invitation or a place brings the past into the hero's present. Introduce each person involved, with who they are to the hero and what they want. The hero first tries to refuse."),
                p("The Memory", "Tell what happened, clearly, and show what the hero left out of their own story.",
                  "Tell the past event plainly as the hero remembers it, then show one detail the hero has not allowed themselves to remember. Make clear what is memory and what is now.",
                  long: "This story is long enough for two memories, the second changing the first."),
                p("The Turn", "Change what the hero believed about what happened or who was to blame.",
                  "A reversal changes the picture: another person's account differs, a fact comes out, or the hero sees their own part more clearly. Its seeds were planted earlier. State plainly what the hero now understands."),
                p("The Honest Act", "Make the hero do the thing they could not do.",
                  "The hero makes a clear act, a confession, an apology, a visit or a thank-you, with a real cost such as pride. Show what each person says and does, plainly, and how it is received."),
                p("A Lighter Load", "Show what has been mended and what the hero carries lightly now.",
                  "Show the hero's life after, what has been mended, what remains and what they now carry more lightly. Keep the ending warm and hopeful. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .literaryTurningPoint, category: .literaryFiction, name: "The Turning Year",
            summary: "A person at a crossroads, a handful of small events, and a decision that opens a hopeful new road.",
            description: "The hero stands at a crossroads: a job, a home, a relationship, a hobby they have put off. Over a short span of time, a handful of small events each show them something new about what they want, until they must decide. The reader always knows what the choice is, what each path would offer and cost, and what each event teaches the hero. The ending is the decision, and it is a hopeful one, with a small price.",
            bestFor: ["Character Study", "Philosophical", "Existential"],
            phases: [
                p("The Crossroads", "Show the hero's life and the decision waiting in it.",
                  "Show who the hero is, what their life looks like, and the choice in front of them. Say plainly what each path is and by when it must be decided. State the central question as one connected line."),
                p("The People Around", "Show how the people close to the hero lean on the choice.",
                  "Introduce the two or three people with opinions about the choice, each with who they are to the hero and what they want for them. One small scene shows what the hero's life would be on each path."),
                p("A Small Event", "Let something ordinary change how the hero sees one of the paths.",
                  "A small event, a conversation, a kindness or a chance meeting, makes one path look different. The hero leans toward it and then away.",
                  long: "This story is long enough for a second small event, pulling the opposite way."),
                p("The Turn", "Change what the hero believed about what they wanted.",
                  "A reversal changes the picture: the hero sees they have been choosing for someone else, or that the thing they wanted is not what they thought. Its seeds were planted earlier. State plainly what they now know."),
                p("The Decision", "Make the hero choose, and say what it costs.",
                  "The hero makes the choice and tells the people it affects. Show how each person takes it, kindly, and what small thing the hero gives up."),
                p("The New Road", "Show the first days of the new course.",
                  "Show what the choice looks like in daily life and what the hero feels about it now. Keep the ending warm and hopeful. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .literaryGathering, category: .literaryFiction, name: "The Gathering",
            summary: "A family or community comes together for an occasion, and old truths come out and are mended.",
            description: "A family or a community gathers for a wedding, a reunion, a birthday, an anniversary or a sale. Over a short span of time, old resentments and secrets come to the surface, gently, and the hero sees the people they love more truly than before. The reader always knows who is who, how each is related to the hero and what each wants. The ending shows what the gathering changed, and the group is closer.",
            bestFor: ["Family Saga", "Domestic", "Campus Fiction"],
            phases: [
                p("The Occasion", "Show why everyone is here and who is coming.",
                  "Show the occasion, the place and the hero's feelings about coming. Introduce the first few people, each with how they are related to the hero and what they want. State the central question as one connected line."),
                p("Arrivals", "Bring the rest of the group in and show the old patterns.",
                  "Introduce the remaining people, three at most in a part, and show the old roles and quarrels falling back into place. Plant one thing that is not spoken about."),
                p("The Unsaid", "Let a quarrel or a secret surface.",
                  "A small slight grows into a quarrel, and a secret or a grievance comes partly into the open. Show each side plainly and what it costs them, with feelings hurt but nobody harmed.",
                  long: "This story is long enough for a second quarrel, between different people, that echoes the first."),
                p("The Turn", "Change what the hero believed about someone they love.",
                  "A reversal changes the picture: a parent, a sibling or an old friend is not who the hero believed, or has a kind reason the hero never knew. Its seeds were planted earlier. State plainly what the hero now sees."),
                p("The Reckoning at the Table", "Bring the group to one honest scene.",
                  "The group is together for a meal, a toast or a long evening, and someone says what has not been said. Show each person's response, plainly and warmly."),
                p("After", "Show who is closer and what the gathering changed.",
                  "Show who is closer, what has been mended, and what the hero takes home. Keep the ending warm. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .literaryUnexpectedFriend, category: .literaryFiction, name: "The Unexpected Friend",
            summary: "A quiet life is gently opened up by a stranger or an unlikely friendship.",
            description: "The hero lives a quiet, settled life with something missing. An unlikely person enters it: a new neighbor, a child, an elder, a stranger, a coworker or even a stray animal. The two have little in common, but over a short span of time each gives the other something the other lacked. The reader always knows who the new person is, what each wants and needs and what changes between them. The story is warm and gently funny, with no tragedy or cruelty. The ending shows the hero's life fuller and the friendship lasting.",
            bestFor: ["Social Commentary", "Magical Realism"],
            phases: [
                p("The Quiet Life", "Show the hero's routine and what is quietly missing.",
                  "Show who the hero is, their daily routine, and what is missing from it without their saying so. State the central question as one connected line, as in your instructions."),
                p("The Stranger", "Bring in the unlikely person and show why they are so different.",
                  "An unlikely person enters the hero's life. Say plainly who they are, why they are there and what they want, and why they are so different from the hero. The hero's first reaction is wary or polite."),
                p("A Growing Bond", "Let the two spend time together and each learn something.",
                  "They share small moments: a task, a meal, a walk, a problem. Each learns something about the other and gives something small. A misstep or disagreement tests the bond, kindly.",
                  long: "This story is long enough for a second shared adventure that deepens the bond and a second small test."),
                p("The Turn", "Change what the hero believed about the friend, or about what they themselves needed.",
                  "A reversal changes the picture: the friend has a hidden need or gift, the hero sees what they have been missing, or the friend turns out to be more than they seemed. Its seeds were planted earlier. State plainly what has changed."),
                p("Making Room", "Make the hero do something for the friend, at a cost to their old ways.",
                  "The hero does something for the friend that costs them their routine, their pride or their comfort, in a clear scene and with people already shown. Show how the friend receives it."),
                p("A Fuller Life", "Show the hero's life now and the friendship that lasts.",
                  "Show the hero's life changed, who is in it now, and what each has given the other. Keep the ending warm and gently funny. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]

    // MARK: Drama
    //
    // Drama here is heartfelt and hopeful (Matt, Dec 4): conflicts, secrets and hard choices hurt feelings and strain bonds, but
    // there is no violence, cruelty, abuse or death on the page, nobody is badly hurt, relationships are mended or understood,
    // and each ending is in hope. Even the Tragedy sub-genre resolves this way. The rule is stated once in the prompt
    // (`MysteryFlowPromptText.lightEndingLine`).

    static let dramaFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .dramaConflict, category: .drama, name: "The Conflict",
            summary: "Two people or sides with needs that cannot both be met, pushed to a showdown and a settlement that mends things.",
            description: "Two people or two sides want things that cannot both be had: a business, a house, a promotion, a verdict. Each is sympathetic, each has a real claim, and the conflict grows with every attempt to settle it. The reader always knows what each side wants, why and what it will cost them. This is a heartfelt story, not a grim one: the conflict hurts feelings but never turns violent or cruel, and nobody is badly hurt. The ending is a settlement that each side can live with, and the relationship is mended.",
            phases: [
                p("Two Claims", "Show the hero, the other side and what each wants.",
                  "Introduce the hero and the person or group they are in conflict with, and say plainly what each wants and why they believe they are right. State the central problem as one connected line, as in your instructions."),
                p("The First Move", "Let each side act and show how it hurts the other.",
                  "One side makes a move, the other responds, and the conflict hardens. Introduce the people who take sides, each with who they are and what they want."),
                p("Escalation", "Raise what is at stake and draw others in.",
                  "The conflict spreads to relatives, colleagues or a court. Each side does something it is not proud of. Show what the hero tells themselves.",
                  long: "This story is long enough for a second escalation that costs the hero a friend, who comes back later."),
                p("The Turn", "Change what the hero believed about the other side or about the real cause.",
                  "A reversal changes the picture: the other side has a reason the hero did not know, the hero was wrong about a fact, or a third party has been using both. Its seeds were planted earlier. State plainly what has changed."),
                p("The Showdown", "Bring both sides face to face.",
                  "The two sides meet in a hearing, a confrontation or a decision. Show what each says plainly and what the hero chooses to do, with a real cost such as pride or a claim given up."),
                p("The Settlement", "Show what was settled and how the relationship is mended.",
                  "Show what each side got and gave up, and the relationship mended or understood. Keep the ending warm and hopeful. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .dramaSecret, category: .drama, name: "The Secret Comes Out",
            summary: "A hidden truth starts to surface, and every relationship around it is tested and mended.",
            description: "Someone has kept a truth hidden for a reason that once seemed good, and it is a hurt feeling or a surprise, never a crime or an abuse. As it begins to surface, each person who is touched by it reacts, and the relationships around it are tested. The reader always knows what the secret is once it is revealed, who knew what and what each person stands to lose. The ending shows the people choosing to forgive and to rebuild, and the family or friends end closer.",
            bestFor: ["Family Drama", "Domestic Drama", "Relationship Drama"],
            phases: [
                p("The Quiet Surface", "Show the hero's life and the people in it, with one thing that does not fit.",
                  "Introduce the hero and the people close to them, each with who they are to the hero. Show one clear sign that something is being kept. State the central problem as one connected line, as in your instructions."),
                p("A Crack", "Let the first piece of the secret show.",
                  "A letter, a slip or a visitor lets part of the truth show. Someone lies to cover it. The hero notices and decides to look closer."),
                p("Pulling at It", "Let the hero learn more and watch the relationships strain.",
                  "The hero learns more, and each person who knew reacts: denial, hurt, relief. Someone's feelings are hurt by the way the hero asks.",
                  long: "This story is long enough for a second layer to the secret that changes the first."),
                p("The Turn", "Change what the hero believed about why it was hidden and by whom.",
                  "A reversal changes the picture: the person who kept the secret did it out of love or fear of losing someone, which changes how to judge them, or the hero's own part in it comes out. Its seeds were planted earlier. State plainly what the truth is."),
                p("Everything Said", "Bring everyone into one honest scene.",
                  "The people involved meet, the truth is said in full and plain words, and each person responds. The hero makes a choice about what to do with it, at a cost such as pride."),
                p("What Is Rebuilt", "Show what is mended and who is closer.",
                  "Show each relationship after the truth, who has forgiven whom, and what the hero now believes. Keep the ending warm and hopeful. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .dramaHardChoice, category: .drama, name: "The Hard Choice",
            summary: "The hero must choose between two things they owe, and finds a way to honor both at a cost.",
            description: "The hero must choose between two loyalties or two goods: a parent and a child, a job and a conscience, a friend and the truth. The story shows each person's side. The reader always knows what each choice would mean and what the hero stands to lose. This is a heartfelt story, not a grim one: the stakes are feelings, loyalty and a career, never a death. The ending is the hero finding a third way that honors both claims at a real cost, and everyone understanding why.",
            bestFor: ["Tragedy", "Medical Drama"],
            phases: [
                p("The Two Claims", "Show what the hero owes to two different people or causes.",
                  "Introduce the hero and the two claims on them, each with who it is, what they want and why the hero owes them. Say plainly why the hero cannot do both. State the central problem as one connected line, as in your instructions."),
                p("Trying to Do Both", "Let the hero try a middle way and see it fail.",
                  "The hero tries to satisfy both claims, and the attempt strains both. Each person shows what they will not accept."),
                p("The Pressure", "Raise the cost of delay and bring in others.",
                  "A deadline arrives or someone is upset by the hero's hesitation. Others offer advice, each with their own interest.",
                  long: "This story is long enough for a second turn of the screw that makes one claim much more urgent."),
                p("The Turn", "Show a third way the hero had not seen.",
                  "A reversal changes the picture: one claim was not what it seemed, one person has a hidden need, or a third option appears that could honor both, at a cost. Its seeds were planted earlier. State plainly what the hero now sees."),
                p("The Choice", "Make the hero take the third way, and say what it costs.",
                  "The hero takes the third way, tells the people it touches and bears their reactions. It costs the hero something real, such as a prize, a plan or pride. Show what each person says, plainly."),
                p("The Consequences", "Show what the choice did and how everyone understands.",
                  "Show what the choice did to each person, how they came to understand it and what the hero now lives with. Keep the ending warm and hopeful. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .dramaComeback, category: .drama, name: "The Comeback",
            summary: "A hero hit by a setback rebuilds with unexpected help and wins back what matters.",
            description: "The hero is knocked down by a setback: a lost job, a failed business, a public embarrassment or a broken plan. The setback is never a death or an abuse. At their lowest, an unexpected helper, a hidden strength or a second chance appears, and the hero must swallow their pride to accept it. The reader always knows what was lost, what the hero wants back and who is helping. The story is moving and uplifting. The ending is a public win that is earned, and the hero finds that what they gained is better than what they lost.",
            bestFor: ["Workplace Drama", "Social Drama"],
            phases: [
                p("The Setback", "Show the hero's life and the setback that knocks them down.",
                  "Show who the hero is, what they had and the setback that takes it away. Say plainly what was lost, who knows and what the hero wants back. State the central problem as one connected line, as in your instructions."),
                p("The Low Point", "Show the hero at their lowest and who notices.",
                  "The hero struggles and hides how bad it is. Introduce the people around them, each with who they are and what they want, including someone who sees what the hero is going through."),
                p("A Helping Hand", "Let an unexpected helper offer a chance and make the hero accept it.",
                  "An unexpected helper offers a hand, a job, a lesson or a place to start. The hero first refuses out of pride, then accepts and takes a small first step.",
                  long: "This story is long enough for a first small win followed by a second setback."),
                p("The Turn", "Change what the hero believed about the setback or the people around them.",
                  "A reversal changes the picture: the setback was not the hero's fault, a doubter is an ally, or a skill the hero dismissed is exactly what is needed. Its seeds were planted earlier. State plainly what has changed."),
                p("The Big Chance", "Make the hero take the public chance and win it with what they have learned.",
                  "The hero faces the decisive chance: a pitch, a contest, a hearing or a performance. They win it using only skills and people already shown, and make a choice with a real cost, such as their pride or the safe option."),
                p("A Better Place", "Show what the hero has now and who is with them.",
                  "Show what the hero rebuilt, who helped, and how what they gained is better than what they lost. Keep the ending warm and uplifting. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]

    // MARK: Comedy
    //
    // Comedy here is kind (Matt, Dec 4): the humor never turns cruel, nobody is hurt, and each ending is warm and funny, including the
    // Dark Comedy and Black Comedy sub-genres, which stay gentle. The rule is stated once in the prompt
    // (`MysteryFlowPromptText.lightEndingLine`).

    static let comedyFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .comedyErrors, category: .comedy, name: "A Comedy of Errors",
            summary: "A small lie or mix-up snowballs into a pile of complications, until everything is exposed.",
            description: "A small lie, a mistaken identity or a mix-up starts the story. Each attempt to fix it makes it bigger, more people get tangled in it, and the hero is forced to keep it going. The reader always knows the truth and who believes what, so the comedy comes from watching the pile-up. The humor is kind, never cruel, and nobody is hurt. The ending is a public exposure, and a warm and funny resolution.",
            bestFor: ["Comedy of Errors", "Farce", "Romantic Comedy"],
            phases: [
                p("The Little Lie", "Start with a small mistake or untruth and why the hero cannot undo it.",
                  "Show the hero's ordinary day and the small lie or mix-up, and say plainly why they cannot take it back. State the central problem as one connected line, as in your instructions."),
                p("The Cover-Up", "Let the hero fix it with a bigger lie and pull in a second person.",
                  "The hero patches the first mistake with a second, and someone else is drawn in. Introduce each new person with who they are and what they believe."),
                p("Pile-Up", "Pile the complications until the hero is juggling three false stories.",
                  "More people, a deadline and a coincidence stack up. Keep a clear record in the narration of who believes what.",
                  long: "This story is long enough for a second wave of complications, each worse than the last."),
                p("The Near Miss", "Bring the hero to the brink of exposure, and change who knows what.",
                  "The hero escapes by a hair, and a reversal changes who knows the truth: someone has known all along, or the lie has helped by accident. Its seeds were planted earlier. State plainly what has changed."),
                p("Everything Out", "Bring everyone into one scene and expose all of it.",
                  "All the people the hero has told stories to meet, and the truth comes out in a funny, clear, public way. Show each person's reaction."),
                p("Straightened Out", "Resolve the mix-up and show what the hero learned.",
                  "Show everyone forgiving and laughing, and what the hero has gained from the mess. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .comedyFishOutOfWater, category: .comedy, name: "Fish Out of Water",
            summary: "A hero in a world they do not understand, bungling, learning, and finding they belong.",
            description: "The hero lands in a world where they do not fit: a new job, a new country, a high-society party, a farm. They bungle the rules, make a friend and an enemy, and slowly find that what makes them odd is also what makes them useful. The reader always knows what the rules of the new world are and how the hero breaks them. The ending is a triumph that comes from being themselves.",
            bestFor: ["Fish-out-of-Water", "Social Comedy"],
            phases: [
                p("Wrong Place", "Drop the hero into the new world and show what they want from it.",
                  "Show the hero's old life briefly and the move into the new place, and say plainly what they need to achieve there and by when. State the central problem as one connected line, as in your instructions."),
                p("Breaking the Rules", "Show the rules of this world and how the hero breaks them.",
                  "Introduce one or two people who explain or enforce the rules, each with who they are and what they want. Show the hero's first big blunder."),
                p("An Ally and a Rival", "Give the hero a friend and an enemy and a first small win.",
                  "The hero finds an ally and makes a rival, and a small success comes from an odd skill or habit. Show what they are learning about the place.",
                  long: "This story is long enough for a second blunder and a second win."),
                p("The Setback", "Take away the hero's footing and change what they thought of the place.",
                  "A reversal changes the picture: the hero is exposed, the ally is not who they seemed, or the rule they relied on was a trap. Its seeds were planted earlier. State plainly what has changed."),
                p("Being Themselves", "Let the hero win by doing it their own way.",
                  "At the big event, the hero uses what makes them odd to solve the problem and show the others what they can do. Show how the others react."),
                p("Belonging", "Show where the hero ends up and what they brought with them.",
                  "Show what the hero kept from the old life, what they took from the new one, and where they now belong. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .comedyGrandScheme, category: .comedy, name: "The Grand Scheme",
            summary: "A ridiculous plan pursued with total commitment, met by ever more absurd obstacles.",
            description: "The hero has a grand, ridiculous goal and pursues it with total seriousness. Each obstacle is more absurd than the last, the people who help are as odd as the people who hinder, and the plan works in a way nobody expected. The reader always knows what the goal is, what the plan is and what the next obstacle is. The ending is a triumph, with a funny near-disaster on the way, and nobody is hurt.",
            bestFor: ["Satire", "Absurdist", "Parody", "Dark Comedy", "Black Comedy"],
            phases: [
                p("The Plan", "Show the hero's grand aim and why it matters so much to them.",
                  "Show the hero and the aim, and say plainly what it is, why they care and by when it must happen. State the central problem as one connected line, as in your instructions."),
                p("Recruiting", "Gather the oddest possible team and the first supplies.",
                  "The hero recruits two or three helpers, each introduced with who they are and one ridiculous skill. Show the plan's steps in plain terms."),
                p("Obstacle One", "Let the first step go wrong in a surprising way and cost the hero something.",
                  "The first step meets an absurd obstacle, a rule, a rival or an accident, and the hero adapts with confidence and poor judgment.",
                  long: "This story is long enough for two obstacles, the second created by the hero's fix of the first."),
                p("It All Goes Sideways", "Change the plan completely and show what the hero is really after.",
                  "A reversal changes the picture: the aim is not what the hero thought it was, a helper has their own plan, or the plan works for the wrong reason. Its seeds were planted earlier. State plainly what has changed."),
                p("The Big Day", "Bring everything to one chaotic event.",
                  "The plan runs, all the people and objects set up earlier come together, and the hero improvises. Keep who is where clear."),
                p("The Result", "Show what the scheme actually achieved.",
                  "Show who got what, what the hero actually gained, and what it says about them. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .comedyOddCouple, category: .comedy, name: "The Odd Couple",
            summary: "Two very different people are forced together, clash hilariously, and become a great team.",
            description: "Two people who could not be more different are forced together by a job, a roof, a road trip or a shared problem. One is neat and one is chaos, one is bold and one is timid. They clash in funny ways, each is driven mad by the other's habits, and then, by accident, they find that each has what the other lacks. The reader always knows who each person is, what each wants and what each does that drives the other up the wall. The humor is kind: nobody is cruel or hurt. The ending is a triumph won together, and a friendship.",
            bestFor: ["Workplace Comedy", "Situational Comedy", "Screwball Comedy"],
            phases: [
                p("Thrown Together", "Introduce both people, why they are opposites and why they are stuck together.",
                  "Introduce both people, each with who they are, what they want and what drives the other mad. Say plainly why they are stuck together and what they must do together by when. State the central problem as one connected line, as in your instructions."),
                p("Clashing", "Let their habits collide and show the first funny disasters.",
                  "Show the two clashing over small things and then over one big thing, in clear, funny scenes. Each tries to change the other and fails. They agree on a grudging truce."),
                p("Making It Work", "Let them stumble into teamwork and each begin to see the other's worth.",
                  "By accident, each uses a trait the other finds annoying to solve a small problem. A rival or an outside problem raises the stakes. Show what each now respects in the other.",
                  long: "This story is long enough for a second small success and a second falling-out."),
                p("The Turn", "Change what each believed about the other.",
                  "A reversal changes the picture: the person who seemed hopeless has a hidden talent, or the one who seemed perfect has a hidden fear. Its seeds were planted earlier. State plainly what each now sees in the other."),
                p("The Big Test", "Make the two face the big problem together and win it each in their own way.",
                  "The big moment arrives, and each succeeds only by using the other's strength as well as their own, with people and objects already shown. One of them gives up some pride or comfort to make it work."),
                p("Best Team", "Show the two as a team and what they gave each other.",
                  "Show the friendship, what each has picked up from the other and how it ends warmly and funnily. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]

    // MARK: Western
    //
    // Westerns here are adventurous, not grim: gunfights are standoffs settled by nerve and wits, nobody is killed or seriously
    // hurt on the page, the villain is beaten, shamed or arrested, and each ending is warm. The same rule is stated once in the
    // prompt (`MysteryFlowPromptText.lightEndingLine`).

    static let westernFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .westernStranger, category: .western, name: "The Stranger Rides In",
            summary: "An outsider arrives in a troubled town, takes a side, and settles it with nerve and wits.",
            description: "A stranger with a past rides into a town that is under the thumb of someone powerful. They want to be left alone, they cannot be, and they finally take the side of the weak. The reader always knows who holds power in the town, what the stranger wants and what each person stands to lose. This is an adventurous story, not a grim one: nobody is killed or seriously hurt on the page. The ending is a showdown won by nerve and wits, in which the one in power is beaten, shamed or arrested, and then a departure.",
            phases: [
                p("The Ride In", "Bring the stranger to the town and show who runs it.",
                  "Show the stranger arriving and what they want, and the town, who holds power in it and what is wrong. Say plainly why the stranger cannot simply ride on. State the central problem as one connected line, as in your instructions."),
                p("The Town", "Introduce the people and show the town's pressure on the stranger.",
                  "Introduce the two or three people who matter, each with who they are and what they want: a person in need, the power in the town and a lawman or a doubter. Show a small test of the stranger's nerve."),
                p("A Line Is Crossed", "Make the town's power do something unfair to someone the stranger has come to like.",
                  "The one in power does something unfair and mean, such as seizing a ranch, closing a well or jailing an innocent person, and the stranger is pushed to act. The stranger makes a first move and pays for it.",
                  long: "This story is long enough for a second unfair act that makes it personal."),
                p("The Turn", "Change what the stranger believed about the town, a friend or their own past.",
                  "A reversal changes the picture: a friend is working for the other side, the stranger's past comes to town, or the one in power has a reason that changes things. Its seeds were planted earlier. State plainly what has changed."),
                p("The Showdown", "Bring the stranger and the power to a face-to-face standoff won by nerve and wits.",
                  "The stranger faces the one in power in a standoff, with clear positions and what each knows. What decides it comes from what has been shown, such as a trick, a witness or a bluff, and the stranger makes a choice with a real cost. Nobody is shot dead."),
                p("Riding Out", "Show what the town is now and where the stranger goes.",
                  "Show the one in power beaten, shamed or arrested, what has changed for the town and for the stranger, and the parting. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .westernLongRide, category: .western, name: "The Long Ride",
            summary: "A journey across hard country, to deliver, to find someone or to get home, and what it makes of the traveler.",
            description: "The hero rides across hard country for a reason: to deliver something, to find someone, to set a wrong right or to get home. The land, the weather and the people met along the way test them. The reader always knows where the hero is, where they are going and what they carry. This is an adventurous story, not a grim one: nobody is killed or seriously hurt on the page, and the dangers are weather, rough country and standoffs settled by wit. The ending is the arrival, and what it costs.",
            bestFor: ["Contemporary Western", "Space Western"],
            phases: [
                p("The Reason to Ride", "Show what sends the hero out and where they must get to.",
                  "Show the hero, what they have lost or been given, and where they must go and by when. Say plainly what happens if they fail. State the central problem as one connected line, as in your instructions."),
                p("Open Country", "Take the hero into the land and show its first danger.",
                  "Show the country, the first hardship (a dry stretch, a river, a rough camp) and what the hero has to ride with. Introduce one traveling companion, with who they are and what they want."),
                p("Strangers on the Trail", "Bring people into the ride who help and who trouble the hero.",
                  "The hero meets people who offer help, a price or a problem, and someone follows them. A companion is tested or parts ways, and can be found again.",
                  long: "This story is long enough for a second stop with a harder moral choice."),
                p("The Turn", "Change what the hero believed about their destination, who they seek or their companion.",
                  "A reversal changes the picture: the person they seek is not what they heard, the destination is not what it seemed, or the companion has another aim. Its seeds were planted earlier. State plainly what has changed."),
                p("The Last Stretch", "Bring the hero to the end of the trail and the final standoff.",
                  "The hero reaches the destination and faces what waits there, with clear positions and only skills and tools already shown. It is settled by wit and nerve, never by killing, and the hero makes a choice with a real cost."),
                p("Where the Trail Ends", "Show what the ride made of the hero.",
                  "Show what was gained and what it cost, and where the hero goes next. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .westernMakingAStand, category: .western, name: "Making a Stand",
            summary: "Settlers or a small community defend their land and their way of life against a stronger force.",
            description: "A family or a small community has built something on the frontier, a ranch, a farm or a town, and a stronger force, such as a railroad, a cattle baron or a gang, wants it. They choose to stand rather than leave. The reader always knows what they are defending, who is against them and what each person is willing to risk. This is an adventurous story, not a grim one: nobody is killed or seriously hurt on the page, and the harm done is to property and peace of mind. The ending shows the stronger force beaten off by courage and cleverness, and what the stand cost and saved.",
            bestFor: ["Frontier Survival", "Western Romance"],
            phases: [
                p("What Is Built", "Show what the hero and their people have made and who wants it.",
                  "Show the land, the work and the people, and the force that comes to take it. Say plainly what is being asked and what refusing will cost. State the central problem as one connected line, as in your instructions."),
                p("The Offer", "Show the pressure, the temptation to leave and the people who disagree.",
                  "The stronger force makes an offer and a threat. Introduce the neighbors and kin, each with who they are and what they want. Some want to take the money and go."),
                p("The First Raid", "Show what the stronger force does and what it costs.",
                  "A first attack costs the community something real, such as a burned barn, scattered cattle or a spoiled well, and frightens them, but no one is badly hurt. The hero chooses to stay and to ask for help, and finds who will come.",
                  long: "This story is long enough for a second attack that is worse than the first, still without anyone being hurt."),
                p("The Turn", "Change what the community believed about their enemy or their own.",
                  "A reversal changes the picture: someone among them sold out, the enemy has a weakness, or a surprising ally appears. Its seeds were planted earlier. State plainly what has changed."),
                p("The Stand", "Bring the fight to the land they are defending.",
                  "The community makes its stand, with clear positions and each person's task, using only people and tools already shown, and wins by courage and cleverness rather than killing. The hero makes a choice with a cost."),
                p("What Stays", "Show what was kept and what was paid.",
                  "Show who stood together, what the land is now, what the stand cost and how the people have changed. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .westernTheBadge, category: .western, name: "The Badge",
            summary: "A new lawman takes charge of a rough town and wins its trust and order with courage and wit.",
            description: "A new marshal, sheriff or deputy takes the badge in a rough frontier town where the law has been a joke. The townsfolk doubt them, a gang tests them, and a bigger scheme lurks behind the trouble. The reader always knows who is who in the town, what the law can and cannot do, and what each person wants. This is an adventurous story, not a grim one: the lawman wins with courage, fairness and wit rather than guns, the outlaws are outwitted and arrested, and nobody is killed or seriously hurt on the page. The ending is a town that trusts its law.",
            bestFor: ["Classic Western", "Western Noir"],
            phases: [
                p("The Badge", "Show the hero taking the badge and why the town needs a lawman.",
                  "Show who the hero is, why they take the badge and what the town is like without any law. Say plainly who is making trouble and what the hero must do by when. State the central problem as one connected line, as in your instructions."),
                p("A Rough Welcome", "Show the town testing the new lawman and who stands with them.",
                  "The gang or the town plays a trick or makes a challenge to see what the hero is made of. Introduce the two or three people who matter, each with who they are and what they want: a doubter, a possible deputy and a person the gang bullies.",
                  long: "This story is long enough for a second test that the hero passes in an unexpected way."),
                p("Trouble in Town", "Let the gang's trouble grow and cost the hero the town's patience.",
                  "The gang's trouble grows, such as stolen cattle, a locked-up shop or a scare in the night, and some townsfolk want the hero gone. The hero keeps to fairness and learns one new fact about who benefits."),
                p("The Turn", "Change what the hero believed about who is behind the trouble.",
                  "A reversal changes the picture: a respected citizen is behind the gang, the gang leader is being used, or an ally has been telling the outlaws what the hero plans. Its seeds were planted earlier. State plainly what has changed."),
                p("High Noon", "Bring the hero and the outlaws to a standoff won by wit and the town's help.",
                  "The hero faces the outlaws in a clear standoff, with positions shown, and wins with a trick, a witness or the townsfolk standing together, using only people and facts already shown. The hero makes a choice with a real cost, such as a friendship or a comfortable plan. Nobody is shot dead."),
                p("The Town's Law", "Show the outlaws arrested and the town trusting its law.",
                  "Show the outlaws arrested or run out of town, the town safe and trusting, and what the hero has become. Keep the ending warm. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]
}
