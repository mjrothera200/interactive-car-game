import Foundation

// Genre flows, part B: Romance, Crime, Historical Fiction, Adventure. See GenreFlowLibrary.swift.

extension GenreFlowLibrary {

    // MARK: Romance

    static let romanceFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .romanceSlowBurn, category: .romance, name: "Slow Burn",
            summary: "Two people drawn together step by step, a real obstacle between them, and a choice to commit.",
            description: "Two people meet and are drawn to each other a little more with every scene. Something real stands between them (a fear, a duty, a past, a secret), they get closer anyway, and the obstacle finally breaks them apart before one of them chooses to commit. The reader always knows what each person wants, what they fear and what has changed between them, and the feelings are said plainly rather than hinted. The ending is the two of them together as a couple, earned by the story.",
            phases: [
                p("The Meeting", "Introduce both people, what each wants, and the spark between them.",
                  "Show the hero and the other person meeting, who each is, what each wants from life, and what each notices about the other. State the central question as one connected line: what keeps them from being together and why it matters to each of them."),
                p("Closer", "Give them time together that they enjoy, and let each discover something that surprises them about the other.",
                  "Put them in a situation where they must work, travel or talk together, and let them enjoy it: a stretch of play, teasing or ease that has nothing to do with the problem. In a scene, not a summary, each learns something that contradicts what they assumed about the other (a gruff person who writes songs, a careful one who can dance) and the other reacts. Plant a small private joke, habit or phrase of their own. Say plainly what each now feels and does not say aloud.",
                  long: "This story is long enough for two such situations, the second more personal than the first."),
                p("The Almost", "Bring them to the edge of a moment and pull them back.",
                  "Show a moment of closeness, a near kiss or an honest conversation, that is interrupted or refused. Make clear why: what each is afraid of. A third person or an old obligation adds pressure."),
                p("The Break", "Let the obstacle push them apart in a way that hurts both.",
                  "The obstacle comes into the open: a secret, a duty, a mistake or a choice made without the other. A reversal changes how one of them sees the other, with seeds planted earlier. They part, and each states what they believe about it. The break costs something they can see (a plan cancelled, something said aloud, a day or more of silence), and the reader should wonder whether they will find their way back."),
                p("The Reckoning", "Make each face what they actually want.",
                  "Apart, each sees what the other gave them and what their fear cost. One of them takes a risk to reach out, and the other must decide how to answer. Say their feelings plainly."),
                p("Together", "Show the choice and what it promises.",
                  "Show the moment they choose each other and what each gives up or risks to do it. One of them says plainly what they are to the other, the story names them a couple, and their private joke or habit comes back. Play at least one full scene of the two together with nothing left to clear up (not a summary of the weeks after), happy and committed. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .romanceEnemiesToLovers, category: .romance, name: "Enemies to Lovers",
            summary: "Two people who clash are forced together, learn they were wrong about each other, and fall.",
            description: "Two people who clash, compete or distrust each other are forced to work together. Under pressure each sees what the other is really like, the dislike turns to respect and then to attraction, and a betrayal or misunderstanding threatens it before they choose each other. The reader always knows why they were enemies, what changes between them and what each feels. The ending is the two of them together as a couple, earned by the story.",
            bestFor: ["Enemies-to-Lovers"],
            phases: [
                p("The Clash", "Show why they are on opposite sides and what each wants.",
                  "Show the hero and the other person in conflict, who each is, what each wants and what each believes about the other. State the central question as one connected line: why they cannot stand each other and what forces them together."),
                p("Forced Together", "Give them a reason they must cooperate and let it go badly at first.",
                  "A job, a deadline, a journey or a shared enemy forces them to work together. Show the friction in specific scenes and one moment where each is, against their will, impressed by the other."),
                p("Cracks", "Let each see something unexpected about the other.",
                  "Show each seeing the other's kindness, skill or pain, and let them enjoy one stretch together that has nothing to do with the feud. In a scene, each learns something that contradicts what they assumed about the other, and the other reacts. Plant a small private joke or habit of their own. The insults get lighter. Say plainly what each is starting to feel and why they refuse to admit it.",
                  long: "This story is long enough for a second such moment that is more honest than the first."),
                p("The Spark", "Bring them close, and then let something put the wall back up.",
                  "A moment of closeness changes things between them, and then an old reason for the feud returns. A reversal changes what one of them believed about the other, with seeds planted earlier. State plainly what each now believes."),
                p("The Fall Out", "Break them apart with a betrayal or a misunderstanding and let both feel it.",
                  "One of them acts on the old reason, or is believed to. The cost lands on both and is something they can see (a plan cancelled, something said aloud, days of silence). Each sees what they lost and what they were wrong about, and the reader should wonder whether they will find their way back."),
                p("Choosing", "Show one of them taking the risk, the other answering, and the two together.",
                  "One of them says plainly what they feel and what they will give up. The other answers with the same feeling, the story names them a couple, and their private joke or habit comes back. Play at least one full scene of the two together with nothing left to clear up (not a summary of the weeks after), happy and committed. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .romanceSecondChance, category: .romance, name: "Second Chance",
            summary: "Two people with a shared past meet again, face what went wrong, and decide whether to try again.",
            description: "Two people who loved each other once meet again. The old hurt is still there, so are the old feelings, and a present problem keeps them together long enough to face what went wrong. The reader always knows what happened between them in the past, what each of them has become and what each wants now. The ending is the two of them together again as a couple, earned by the story.",
            bestFor: ["Second-Chance Romance", "Friends-to-Lovers"],
            phases: [
                p("The Return", "Bring them back into each other's lives and say plainly what happened before.",
                  "Show the hero and the other person meeting again after time apart, and state in plain words what they were to each other, how it ended and why. Say what has brought them together now."),
                p("Old Habits", "Let the old ease and the old hurt both surface.",
                  "Show the comfort of old jokes and shared knowledge, and the sting of the unsaid. Show, in a scene, each discovering something that contradicts what they assumed about who the other has become, with the other reacting, and let them enjoy a stretch together that has nothing to do with the problem. Introduce the people around them now, each with who they are to the hero. State the central question as one connected line."),
                p("What Was Never Said", "Let the truth about the past come out and change how each sees it.",
                  "A conversation or a discovery shows that each person has believed something wrong about why it ended. A reversal changes how one of them sees the past, with seeds planted earlier. Say plainly what each now understands.",
                  long: "This story is long enough for a second honest conversation that goes further than the first."),
                p("The Test", "Make a present choice show whether they have really changed.",
                  "A new situation puts the old problem in front of them again. Show whether each acts differently than they did before, and one of them falls back on the old habit and hurts the other."),
                p("The Distance", "Let them separate once more and feel what that means.",
                  "They step back, each for a clear reason, and the cost is something they can see (a plan cancelled, something said aloud, days of silence). Show what each regrets and what each is willing to change, and let the reader wonder whether they will find their way back."),
                p("Again", "Show the second chance being taken, and what is different this time.",
                  "One of them reaches out and says plainly what is different now. The other answers with the same feeling, each promises something, the story names them a couple, and an old joke or habit of theirs comes back. Play at least one full scene of the two together again with nothing left to clear up (not a summary of the weeks after), happy and committed. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .romanceCrossedWires, category: .romance, name: "Crossed Wires",
            summary: "A mix-up and a string of misunderstandings keep two people apart, until the truth comes out and they come together.",
            description: "Two people are drawn to each other, but a mix-up and then a series of misunderstandings keep them apart: a message read the wrong way, a stranger mistaken for a rival, a kind act taken for something else. The reader always knows the truth, what each person believes and why, so the story is clear even though the two cannot see it. The misunderstandings are innocent and often funny, never cruel, and nobody lies out of spite or is truly hurt. By the end the truth comes out, each is moved to find how much the other cared, and they come together warmly.",
            bestFor: ["Romantic Comedy"],
            phases: [
                p("The Meeting", "Introduce both people and the first small mix-up that makes them misread each other.",
                  "Introduce both people, what each wants and why they are drawn to each other. Show one small, specific mix-up (a wrong name, a message sent to the wrong person, a kindness misread) that leaves each believing something untrue about the other. Say plainly what is true and what each believes. State the central question as one connected line."),
                p("Crossed Wires", "Let a second misunderstanding build on the first.",
                  "A second misunderstanding stacks on the first, so each person acts on the wrong idea and the other misreads the action. Between the mix-ups let them enjoy each other: a moment of real ease, a scene in which each learns something about the other that contradicts what they assumed, and a small private joke of their own. Keep it clear to the reader what is true, what each believes and why each reads the other's actions that way.",
                  long: "This story is long enough for a third misunderstanding, from a different cause, that makes the first two harder to untangle."),
                p("Tangled Up", "Let the mix-ups multiply and pull in friends until each feels the other has lost interest.",
                  "A friend, a rival or a family member, meaning well, makes things worse. The mix-ups pile up and each person wrongly decides that the other does not care. They part, hurt but not angry, with something small and visible lost (a missed walk, a message that goes unanswered), and the reader should wonder whether they will find each other again. Keep it gentle and clear who believes what."),
                p("The Turn", "Reveal what really happened and how the misunderstandings began.",
                  "A reversal changes the picture: one of them learns what the other really meant, what the message really said or who the stranger really was. Its seeds were planted earlier. State plainly the truth, how each misunderstanding arose and what one of them now sees about the other."),
                p("Setting It Straight", "Make one of them take a risk to say the truth plainly.",
                  "One of them takes a brave, plain-spoken step to put it right, using only people and facts already shown, and risks embarrassment or a public confession. The other answers. Nobody is hurt. Let the first scene after the truth is out play in full."),
                p("Together", "Show the two together and what they learned about speaking plainly.",
                  "One of them says plainly what they are to the other and the story names them a couple. Play at least one full scene of the two together with nothing left to clear up (not a summary of the weeks after), happy and committed, able to laugh at the mix-up, with their private joke coming back. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]

    // MARK: Crime
    //
    // One principle governs every Crime flow (Matt, Dec 4): the hero is never the villain. Either the hero helps solve the crime
    // and bring the culprit to justice, or the hero begins on the wrong side and turns good, making things right before the end.
    // Crime is also clever and light, not violent: the crimes are thefts, cons, schemes and rackets, nobody is killed or
    // seriously hurt on the page, anyone who goes missing is found safe, and each ending is warm. The same rules are stated once
    // in the prompt (`MysteryFlowPromptText.lightEndingLine`).

    static let crimeFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .crimeTheCase, category: .crime, name: "The Case",
            summary: "A crime has been committed, and the hero follows the trail, matches wits with the culprit and catches them.",
            description: "A crime has been committed, such as a theft, a fraud, a forgery or a swindle, and the hero is the one who sets out to solve it: a detective, an officer, a lawyer, a reporter or an ordinary person who will not let it go. The reader may learn early who is responsible; the question is how the hero proves it and catches them. The culprit is clever and pushes back, and the hero follows clues the reader can see. This is a clever, satisfying story, not a grim one: the crime is nonviolent, nobody is killed or seriously hurt on the page, and the hero never crosses the line themselves. The ending catches the culprit, makes the harmed whole and costs the hero something.",
            bestFor: ["Detective Crime", "Police Crime", "True-Crime-Inspired Fiction", "Courtroom / Legal"],
            phases: [
                p("The Crime", "Show the crime, who was harmed and why the hero is the one to solve it.",
                  "Show what was done, to whom and what it cost them, and why the hero takes the case. Say plainly what the hero knows and does not know. State the central problem as one connected line, as in your instructions."),
                p("The Leads", "Give the hero the first clues and the people who might be responsible.",
                  "The hero finds the first clues and talks to the people involved. Introduce them, two or three at a time, each with who they are and what they want or hide, and keep it clear what each clue points to.",
                  long: "This story is long enough for a second, separate clue that seems to point to someone else."),
                p("The Pressure", "Let the culprit push back and cost the hero a lead or an ally.",
                  "The culprit covers their tracks, shifts blame or turns someone against the hero. The hero loses a lead, a witness or an ally's trust, but learns one new fact about how the crime was done."),
                p("The Turn", "Overturn who the hero thought was responsible, or why.",
                  "A reversal changes the picture: the person suspected is innocent, the crime was done for a different reason, or someone the hero trusted is involved. Its seeds were planted earlier. State plainly what the hero now understands."),
                p("The Trap", "Make the hero catch the culprit with what they have learned.",
                  "The hero sets a trap or makes a confrontation using only clues, people and places already shown. It is clever and tense, nobody is hurt, and the hero makes a choice with a real cost, such as a source's trust or a promise."),
                p("Case Closed", "Show the culprit caught, the harmed made whole and what it cost the hero.",
                  "Show the culprit caught, those who were harmed made whole, and what the hero gained and lost. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .crimeRiseAndFall, category: .crime, name: "Going Straight",
            summary: "The hero is drawn into a criminal world, climbs, then turns against it and sets things right.",
            description: "The hero enters a criminal world for a reason the reader understands, and for a while gains money and standing. The crimes are the clever, nonviolent kind, such as rackets, smuggling, scams and bootlegging, and nobody is killed or seriously hurt on the page. Then the hero meets the real people the scheme is hurting, doubts, and finally turns against it: they give up what they gained, help bring the ring down and repay what was taken. The reader always knows who holds power, who owes whom and what the hero is willing to do. The hero ends on the right side, forgiven and starting again.",
            bestFor: ["Gangster", "Mafia", "Organized Crime", "Criminal Underworld", "Prison"],
            phases: [
                p("The Door", "Show why the hero enters this world and who lets them in.",
                  "Show the hero's need and the person who offers a way in. Say plainly what the organization does and what the hero is asked to do first. State the central problem as one connected line."),
                p("The Climb", "Let the hero succeed and show what it feels like.",
                  "Show the hero's early wins, the people who rely on them, and the rules of this world. Introduce the boss, a friend and a rival, each with who they are and what they want."),
                p("The Doubt", "Make the hero meet the people the scheme hurts and start to doubt.",
                  "The hero is asked to cheat or betray someone, meets a real person who will be hurt by it, and cannot look away. The hero hesitates or does it and regrets it. Show what the hero tells themselves and what it costs the person they cared about.",
                  long: "This story is long enough for a second compromise, harder to excuse than the first."),
                p("The Turn", "Turn someone against the hero and show what the scheme really is.",
                  "A reversal changes the picture: the boss, the friend or the rival acts against the hero, or the hero learns the scheme is worse than they were told, for a reason that was planted earlier. State plainly what has happened and what the hero now has to decide."),
                p("Making It Right", "Make the hero turn against the scheme, at a cost.",
                  "The hero chooses to put it right: they give up what they gained, return what was taken, and help the authorities or the victims bring the ring down, using only people, places and facts already shown. It costs the hero their standing and their money. Nobody is hurt."),
                p("A Clean Slate", "Show the ring caught, the victims repaid and the hero starting again.",
                  "Show who was caught, the victims repaid, the consequence the hero accepts and how they are forgiven, and who they have become. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .crimeDoubleCross, category: .crime, name: "The Double Cross",
            summary: "An honest hero takes a job from a client who is lying, and turns the trap around.",
            description: "The hero is honest: a private investigator, a fixer, a lawyer, a courier or an ordinary person who takes a job that looks simple, for a client who is lying. They are pulled into a web of people who each want something else, and the real criminals are using the hero without the hero knowing. Every deal has a hidden side. The reader always knows what the hero is told, what they have seen and who has a reason to lie. This is a clever, twisty story, not a grim one: the trouble is cons, forgeries and stolen goods rather than violence, and nobody is killed or seriously hurt on the page. The hero turns the trap around, sees the guilty caught and is cleared.",
            bestFor: ["Noir", "Neo-Noir", "Revenge Crime"],
            phases: [
                p("The Client", "Show the hero taking an honest job from someone whose story is too neat.",
                  "Show the hero's situation and why they need the work, then the client and the job. Say plainly what the hero is asked to do, which is honest on its face, and what they are paid. State the central problem as one connected line."),
                p("The Setup", "Pull the hero into the job and show the first thing that does not fit.",
                  "The hero starts the job. Introduce the people around it, each with who they are and what they want. One fact does not match what the client said."),
                p("The Web", "Show that each person wants something different and that the hero is being used.",
                  "The hero learns the stakes are larger than they were told, and something valuable vanishes or someone disappears and is found safe later. The hero is now in a bind, and may even look guilty, from more than one side.",
                  long: "This story is long enough for a second layer: another party with another agenda."),
                p("The Double Cross", "Change who the hero thought they were working for.",
                  "A reversal changes the picture: the client, a partner or the hero's contact has been playing them all along, with seeds planted earlier. State plainly what the hero understands now."),
                p("Turning the Tables", "Make the hero use what they know to expose the scheme.",
                  "The hero sets their own trap, honestly and cleverly, using people, facts and places already shown, to expose the scheme and clear their name. The hero makes a choice with a cost: what to give up, or whom to disappoint. Nobody is hurt."),
                p("Paid in Full", "Show the guilty caught, the hero cleared and what the hero owes.",
                  "Show who is caught or shamed, the hero cleared, who is made whole, and what the hero has become. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .crimeHeist, category: .crime, name: "The Job",
            summary: "A thief joins a crew and a plan, then turns the job into putting things right.",
            description: "The hero is a thief or a con artist who joins a crew to pull off a job against a target. The story shows the plan clearly, the crew's skills and tensions, the moment the plan meets reality, and the improvisation that follows. Then the hero learns that the target has cheated or robbed others, or that the person behind the job is the real crook, and decides to turn the job around: to recover what was taken and return it to its rightful owners, and to see the real crook caught. The reader always understands what the plan is, who does what and what has changed. This is a fun, clever caper, not a grim one: nobody is hurt. The hero ends on the right side, having given up their share and made things right.",
            bestFor: ["Heist", "Caper", "Con Artist"],
            phases: [
                p("The Offer", "Show what the target is, why the hero needs it and who asks them in.",
                  "Show the hero's situation and the job: what is to be taken, from whom and why now. Say plainly what is in it for the hero and what they risk. State the central problem as one connected line."),
                p("The Crew", "Assemble the team and show what each person brings and wants.",
                  "Gather two or three specialists, each introduced with their skill, what they want and one thing that might go wrong. Lay out the plan in clear steps."),
                p("The Setup", "Prepare, and plant the one thing that will matter later.",
                  "Show the preparation, a rehearsal or a scouting trip, and one tension in the crew. Plant, quietly, a detail the plan depends on, a weakness in it, and a first hint that the target or the person behind the job is not what the hero was told.",
                  long: "This story is long enough for a second setup problem that forces the plan to change."),
                p("The Job", "Run the plan and show who the real crook is.",
                  "Run the job in clear steps, who does what and where. A reversal ruins the plan: the target is not the villain, the person behind the job is the real crook, or the job was a setup. Its seeds were planted earlier. State plainly what the hero now understands and what they will do about it."),
                p("Making It Right", "Make the hero turn the job around to put things right.",
                  "The crew improvises using only skills and tools already shown, to recover what was taken and return it to its rightful owners and to catch the real crook. The hero chooses to give up their own share, and it costs them. Nobody is hurt."),
                p("Square at Last", "Show everything returned, the real crook caught and the hero on the right side.",
                  "Show the getaway with the whole crew safe, what was returned and to whom, the real crook caught, and what the hero has gained and lost. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]

    // MARK: Historical Fiction
    //
    // Historical stories here show the period honestly but gently (Matt, Dec 4): hardship and danger are real, but nobody is killed
    // or seriously hurt on the page, there is no graphic violence, anyone lost or separated is found, and each ending is warm and
    // hopeful. The rule is stated once in the prompt (`MysteryFlowPromptText.lightEndingLine`).

    static let historicalFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .historyCaughtInHistory, category: .historicalFiction, name: "Caught in History",
            summary: "An ordinary person swept into a real upheaval, forced to choose how to act, who helps others through it.",
            description: "An ordinary person is caught in a historical upheaval (a siege, a revolution, a plague scare, a flood, a great fire or a change of rulers) and must decide how to act. The story shows the period through one person's life: what they eat, fear and believe, and what the event changes. The reader always knows when and where we are, who holds power and what the hero stands to lose. This is a hopeful story, not a grim one: the hardship is real, such as lost homes, hunger, fear and separation, but nobody is killed or seriously hurt on the page, there is no graphic violence, and the hero and the people they care about come through. The ending shows what the choice cost and what was saved.",
            phases: [
                p("Ordinary Life", "Show the hero's world in its time and the trouble that is coming.",
                  "Show who the hero is, what their days are like in this place and period, and the first sign of the upheaval. Say plainly when and where it is. State the central problem as one connected line, as in your instructions."),
                p("The Storm Breaks", "Bring the event into the hero's life and cost them something.",
                  "The event reaches the hero: a lost home or livelihood, a harsh new law, a soldier at the door. Show what changes and what the hero must do now. Introduce the people the hero depends on, each with who they are to the hero."),
                p("A Side Must Be Chosen", "Force the hero to choose how to act.",
                  "The hero is pressed to take a side, hide someone or look away. Show the choice and why each option is risky in this time. The hero chooses and pays for it.",
                  long: "This story is long enough for a second choice, harder than the first and involving someone close."),
                p("The Turn", "Overturn what the hero believed about the event or someone close.",
                  "A reversal changes the picture: someone is not what they seemed, the news was false, or the hero's choice had a consequence they did not foresee. Its seeds were planted earlier. State plainly what has changed."),
                p("The Hardest Day", "Bring the hero to the hardest moment of the upheaval, and through it.",
                  "The hero faces the event at its hardest, using only skills and allies already shown. They must choose whom or what to protect, find a way to bring everyone through, and it costs them something. Nobody is killed or seriously hurt."),
                p("A New Start", "Show the world after, what was saved and how the hero will live now.",
                  "Show what was lost, what survived, who found one another again and how the hero will live now. Keep the ending warm and hopeful. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .historyLifeInItsTime, category: .historicalFiction, name: "A Life in Its Time",
            summary: "A person who wants more than their era allows, and what they win and lose pushing against it.",
            description: "A hero wants something their time and place do not allow: an education, a trade, a marriage, a freedom. The story shows the rules of the era plainly, the people who enforce and bend them, and what the hero risks. The reader always knows what the hero wants, what stands in the way and what each step costs. The ending shows what they achieved and what it cost, and it is a hopeful one.",
            bestFor: ["Georgian", "Regency", "Victorian", "Edwardian", "Historical Romance", "Renaissance"],
            phases: [
                p("The Limit", "Show the hero, what they want and the rule that forbids it.",
                  "Show the hero's life in its time and place, what they want, and the rule, custom or person that stands in the way. State the central problem as one connected line, as in your instructions."),
                p("A First Step", "Let the hero take a small risk and learn the cost.",
                  "The hero tries something, and someone helps or warns them. Introduce a mentor, a rival and someone who would be hurt by the hero's success, each with who they are and what they want."),
                p("Allies and Obstacles", "Show the hero gaining ground and meeting the system's response.",
                  "The hero makes real progress and the powers that be push back. Show exactly how: a law, a refusal, a scandal. The hero pays for progress with a relationship or a comfort.",
                  long: "This story is long enough for a second step forward and a second response that is harsher than the first."),
                p("The Turn", "Overturn what the hero thought was holding them back or who was helping.",
                  "A reversal changes the picture: an ally has a motive, an enemy offers help, or the rule has an exception that costs more than the rule. Its seeds were planted earlier. State plainly what has changed."),
                p("The Test", "Make the hero stake what they have on a public moment.",
                  "The hero faces the decisive moment: an exam, a trial, a vote, a departure. The outcome depends on what they have learned and the choice they make, at a cost."),
                p("A Life Made", "Show what the hero won and what they paid.",
                  "Show the hero's new place, the people who stood by them and what the era will and will not let them keep. Keep the ending warm and hopeful. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .historySecretMission, category: .historicalFiction, name: "The Secret Mission",
            summary: "A dangerous task in a real period: carry, find, rescue or hide something, and see it through.",
            description: "The hero takes on a dangerous task in a real historical setting: carrying a message, finding a person, hiding someone, or smuggling something out. The period's checkpoints, laws and customs make it hard, and every helper is a risk. The reader always knows what the task is, what the period's dangers are and who can be trusted. This is a tense but hopeful story, not a grim one: nobody is killed or seriously hurt on the page, there is no graphic violence, and the hero is stopped by locked doors and suspicious officials, not by bloodshed. The ending is the task completed and everyone safe, and what it cost the hero.",
            bestFor: ["Cold War", "World War II", "World War I", "Historical Thriller", "Alternate History"],
            phases: [
                p("The Task", "Give the hero a dangerous task, a deadline and a reason they cannot refuse.",
                  "Show the hero's situation and the person who gives them the task. Say plainly what must be done, where, by when, and what happens if it fails. State the central problem as one connected line, as in your instructions."),
                p("Setting Out", "Send the hero into the first stage and teach them the period's dangers.",
                  "Show the journey's first stage and the period's specific obstacles: papers, curfews, tolls, informers. Introduce a helper and a threat, each with who they are and what they want."),
                p("The Net Tightens", "Cost the hero a safe route and a helper.",
                  "A checkpoint, a betrayal or a closed road forces a change of plan. The hero loses a helper or a disguise, and the helper is held or sent away but is not harmed. Keep the route and the places clear.",
                  long: "This story is long enough for a second stage with a new danger and a new helper."),
                p("The Turn", "Overturn what the hero believed about the task, the giver or a helper.",
                  "A reversal changes the picture: the task is not what it seemed, the person who sent the hero has another aim, or a helper is not who they said. Its seeds were planted earlier. State plainly what the hero now knows."),
                p("The Last Mile", "Bring the hero to the final obstacle and make them choose.",
                  "The hero attempts the final stage using only skills, papers and allies already shown. They must choose between the task and a person, find a way to save both, and the choice costs them something. Nobody is hurt."),
                p("Delivered", "Show the task completed and everyone safe.",
                  "Show the task succeeded, who was helped, everyone safe, and what the hero carries. Keep the ending warm. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .historyMysteryOfThePast, category: .historicalFiction, name: "The Mystery of the Past",
            summary: "The hero uncovers a hidden truth or a lost treasure from an earlier time, and the answer puts an old wrong right.",
            description: "The story is set in the chosen period, and the hero comes across a puzzle left by an earlier time: an odd object, a carved mark, a family tale that does not add up, a sealed room or a lost treasure. Following it, the hero finds out what really happened long ago, and the old story everyone believed turns out to be wrong. The reader always knows what the hero has found, what it might mean and who wants it left alone or found first. This is a curious, satisfying story, not a grim one: the old wrongs were thefts, lies and lost heirlooms, never killings, nobody is killed or seriously hurt on the page, and the truth puts something right. The ending reveals what happened, returns what was lost and clears a name.",
            bestFor: ["Historical Mystery"],
            phases: [
                p("The Clue", "Show the hero finding the clue from an earlier time and why it matters.",
                  "Show the hero in their time and place, and the odd object, carved mark or family tale that does not add up. Say plainly what the hero wonders and why it matters to a named person. State the central problem as one connected line, as in your instructions."),
                p("Following the Trail", "Give the hero their first leads and the people who know pieces of the story.",
                  "The hero follows the clue to the first answers. Introduce the people who know part of the story, two or three at a time, each with who they are and what they want, including someone who would rather it stay buried.",
                  long: "This story is long enough for a second trail, from a different clue, that seems to lead to a different answer."),
                p("The Rival", "Let a rival or an obstacle cost the hero a lead and show who the past people really were.",
                  "A rival who wants the treasure or the secret, or a keeper of the old story, blocks the hero. The hero loses a lead but learns who the people of the earlier time really were and one thing the old story left out. Nobody is hurt."),
                p("The Turn", "Overturn what everyone believed about the old story.",
                  "A reversal changes the picture: the person blamed long ago was innocent, the lost treasure is something other than what the legend said, or the hero is tied to the old story. Its seeds were planted earlier. State plainly what really happened."),
                p("The Reveal", "Make the hero find the answer and decide what to do with it.",
                  "The hero reaches the hidden place or proof using only clues and people already shown, and faces a choice with a real cost, such as giving up a prize or a reputation to do right. Nobody is hurt."),
                p("Setting the Record Straight", "Show the truth told, what was lost returned and a name cleared.",
                  "Show the truth told, what was lost returned to its rightful people, an old wrong put right and what the hero gained and gave up. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]

    // MARK: Adventure
    //
    // Adventure here is exciting but light (Matt, Dec 4): real peril is welcome, such as a booby trap, a rockfall, a storm, a chase
    // or a trap door, and the hero is threatened, but the hero escapes it by wit and effort and ends unharmed or with a scrape.
    // Nobody is killed or seriously hurt on the page, anyone lost, stranded or captured is found or freed, rivals are outwitted
    // or reform, and each ending is warm and triumphant. The rule is stated once in the prompt
    // (`MysteryFlowPromptText.lightEndingLine`).

    static let adventureFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .adventureExpedition, category: .adventure, name: "The Expedition",
            summary: "A team sets out to reach somewhere no one has been, and faces the land and each other.",
            description: "A team sets out to reach or find something in difficult country. The land is the first opponent, the team's tensions are the second, and the discovery at the end is not what they expected. The reader always knows where the team is, what supplies are left and what each person wants. This is an exciting story, not a grim one: the dangers are real, such as storms, steep climbs, rockfalls and booby-trapped passages, and the hero is threatened by them, but the team escapes each one and nobody is killed or seriously hurt on the page. The ending is the arrival, and what it cost to get there.",
            phases: [
                p("The Goal", "Name what the team is going for, why, and who is going.",
                  "Show the hero, the goal and the reason it matters, and gather the team. Introduce each member with their role and what they want. State the central problem as one connected line, as in your instructions."),
                p("The Departure", "Set out, and show the first hardship.",
                  "Show the start of the journey and the land. Give the first hardship and what it teaches the team about the road. Keep the route and supplies clear."),
                p("The Hard Country", "Test the team against the land and against each other.",
                  "A serious hazard, such as bad weather, a rockfall or a lost route, strains the team and threatens the hero, who escapes it by wit and effort. A disagreement splits them over what to do. One member is separated from the group, or leaves in a huff, and is found or returns. Include a close call: the hero is in sudden physical danger (a rope bridge snapping, rapids, a rockfall) and gets out by their own effort or someone else's, at a cost.",
                  long: "This story is long enough for a second hazard that is worse than the first and tests a different part of the team."),
                p("The Turn", "Overturn what the team believed about their destination or their guide.",
                  "A reversal changes the picture: the goal is not where it was said to be, someone has a hidden aim, or the map was wrong in a way that matters. Its seeds were planted earlier. State plainly what has changed."),
                p("The Arrival", "Bring them to the goal and make them pay for it.",
                  "The team reaches the goal and faces its last danger, such as a booby-trapped passage or a flooding chamber, using only skills and supplies already shown. The hero is threatened and escapes, and makes a choice about what to take, what to leave and who to help. It costs something, such as a tool, a plan or a prize, and nobody is hurt. Make the danger physical and immediate: the hero or someone with them is caught in real peril, and is saved by a choice or a friend, at a cost."),
                p("The Way Back", "Show the return and what each person brings home.",
                  "Show the journey back, what was found, what was given up, and how the hero has changed. Keep the ending warm and triumphant. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .adventureTreasureRace, category: .adventure, name: "The Treasure Race",
            summary: "Clues, rivals, a race to the prize, and a double cross at the last door.",
            description: "A treasure, a lost place or a legendary object waits at the end of a trail of clues, and rivals race to it. Each clue is solved in a way the reader can follow, the rivals are clear and the hero's team must choose whom to trust. The reader always knows what the prize is, where the next clue points and who is ahead. This is an exciting story, not a grim one: the hero is threatened by booby traps and tight spots and escapes them, the rival is outwitted rather than hurt, and nobody is killed or seriously hurt on the page. The ending is the vault, the double cross and the escape.",
            bestFor: ["Treasure Hunt", "Lost Civilization", "Pirate", "Archaeological"],
            phases: [
                p("The Legend", "Show the prize, the first clue and why the hero is after it.",
                  "Show what the prize is, the legend behind it, and how the hero gets the first clue. Say plainly what finding it would mean to a named person. State the central problem as one connected line, as in your instructions."),
                p("The First Clue", "Solve the first puzzle and meet the rival.",
                  "The hero solves a clue, with the reasoning shown in clear steps. A rival appears, with who they are and what they want, and gets a piece of the trail too."),
                p("The Trail", "Chase the clues across places and let the rival take a lead.",
                  "The trail leads across two or more places, with a tight spot or a trap on the way that the hero escapes. The rival gets ahead, and the hero loses something, such as a map or a companion who is separated and found again, to catch up. Introduce the teammates, each with a skill. Include a close call: the hero is in sudden physical danger (a rope bridge snapping, rapids, a rockfall) and gets out by their own effort or someone else's, at a cost.",
                  long: "This story is long enough for a second leg of the trail, with a harder puzzle."),
                p("The Double Cross", "Reveal that someone is not who they said.",
                  "A reversal changes the picture: a teammate, a guide or a client has been working against the hero, or the prize is not what the legend said. Its seeds were planted earlier. State plainly what has changed."),
                p("The Vault", "Bring the race to the prize and the last trap.",
                  "The hero and the rival reach the prize and its last guard or booby trap. The hero is threatened and escapes it with puzzles, skills and tools already shown. The hero makes a choice between the prize and a person, and finds a way to keep the person safe. Make the danger physical and immediate: the hero or someone with them is caught in real peril, and is saved by a choice or a friend, at a cost."),
                p("The Prize", "Show who got what and what it was really worth.",
                  "Show what the hero takes away, how the rival is outwitted, caught or reformed, what happens to the prize, and what it meant. Keep the ending warm and triumphant. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .adventureAgainstTheWild, category: .adventure, name: "Against the Wild",
            summary: "Stranded and on their own, the hero must find food, shelter and a way home.",
            description: "The hero is stranded in the wild with little and must find food, shelter and a way home. Nature is the opponent, resources are limited, and every decision has a cost. The reader always knows what the hero has, what they need next and what the danger is. This is an exciting story, not a grim one: the wild is dangerous and the hero is threatened by cold, storms, steep ground and wild animals, but gets through by skill and effort, and nobody is killed or seriously hurt on the page. The ending is rescue or escape, earned by the hero's own work.",
            bestFor: ["Survival", "Arctic/Antarctic"],
            phases: [
                p("Stranded", "Show how the hero is left alone and what they have.",
                  "Show the accident or the event that strands the hero, who is with them, and what they have in hand. Say plainly what they need most and how long they can last. State the central problem as one connected line, as in your instructions."),
                p("The Basics", "Let the hero secure water, warmth and shelter, and make a first mistake.",
                  "Show the hero's first steps in clear detail and a mistake that costs them something. Introduce the one or two others with them, each with who they are and what they can do."),
                p("The Long Days", "Wear down the hero's supplies and hope, and test who they travel with.",
                  "Time passes, supplies fall, and conflict or a small injury grows. The hero tries to be found and fails. Keep a running sense of what is left. Include a close call: the hero is in sudden physical danger (a rope bridge snapping, rapids, a rockfall) and gets out by their own effort or someone else's, at a cost.",
                  long: "This story is long enough for a second failure that forces a bolder plan."),
                p("The Turn", "Overturn what the hero believed about where they are or what they can do.",
                  "A reversal changes the picture: the place is not what it seemed, help is further or nearer than thought, or a person has been hiding something. Its seeds were planted earlier. State plainly what has changed."),
                p("The Push", "Make the hero attempt the crossing, climb or escape that could end it.",
                  "The hero stakes everything on one attempt, using only skills and tools already shown, and is threatened by a hard crossing or climb but gets through. Someone is put at risk, and the hero finds a way to bring everyone through at a cost. Make the danger physical and immediate: the hero or someone with them is caught in real peril, and is saved by a choice or a friend, at a cost."),
                p("Out", "Show the rescue or the arrival and what it did to the hero.",
                  "Show how the hero gets out, who is with them, and what they now know about themselves. Keep the ending warm and triumphant. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .adventureGreatEscape, category: .adventure, name: "The Great Escape",
            summary: "The hero is trapped or captured and, with wits and allies, gets everyone out safely.",
            description: "The hero, and perhaps others, is trapped or captured by a rival, a storm, a jungle or an ancient place: locked in a fortress, held on a ship, lost in a cave system or sealed in a temple. The story is a clear plan against a clear obstacle. The reader always knows where the hero is held, what the walls, guards or traps are, what the hero has to work with and who is helping. This is an exciting story, not a grim one: the danger is real, such as a trap, a chase or a collapsing passage, and the hero is threatened but escapes each time, and nobody is killed or seriously hurt on the page. The ending is a clever, hard-won escape in which everyone gets out safely.",
            bestFor: ["Swashbuckling", "Jungle Adventure", "Maritime"],
            phases: [
                p("Caught", "Show how the hero is trapped and what holds them.",
                  "Show how the hero is captured or trapped, who else is held with them, who or what holds them and why. Say plainly what the hero has in hand. State the central problem as one connected line, as in your instructions."),
                p("Taking Stock", "Show the layout, who can help and the first attempt that fails.",
                  "Show the place clearly: where the walls, doors, guards and traps are. Introduce one or two others, each with who they are and what they can do, and show a first attempt that fails. Keep the map clear."),
                p("The Plan", "Let the hero make a plan and set it in motion.",
                  "The hero makes a plan using only things, people and facts already shown, and starts it. A complication puts the hero in a tight spot, which they escape by wit.",
                  long: "This story is long enough for a first plan that fails and a second plan that is bolder."),
                p("The Turn", "Overturn what the hero believed about the captor, the place or an ally.",
                  "A reversal changes the picture: a guard is willing to help, the way out is somewhere else, the captor has a reason, or a fellow prisoner has a secret. Its seeds were planted earlier. State plainly what has changed. Include a close call: the hero is in sudden physical danger (a fall from a wall, a guard's near catch, a collapsing tunnel) and gets out by their own effort or someone else's, at a cost."),
                p("The Breakout", "Make the hero run the escape through clear obstacles.",
                  "The hero leads the escape through the obstacles shown earlier, such as a trap, a chase or a collapsing passage, threatened but escaping each time, using only things already shown. The hero makes a choice that costs them something, and everyone gets out. Make the danger physical and immediate: the hero or someone with them is caught in real peril, and is saved by a choice or a friend, at a cost."),
                p("Free", "Show everyone free and safe, and what the hero gained and gave up.",
                  "Show everyone free and safe, the captor outwitted, caught or reformed, and what the hero gained and gave up. Keep the ending warm and triumphant. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]
}
