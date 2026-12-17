import Foundation

// Genre flows, part A: Fantasy, Science Fiction, Thriller, Horror. See GenreFlowLibrary.swift.

extension GenreFlowLibrary {

    // MARK: Fantasy

    static let fantasyFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .fantasyQuest, category: .fantasy, name: "The Quest",
            summary: "A journey to find, deliver or destroy something that will put a wrong right, with companions, trials and a price.",
            description: "The hero sets out on a journey with a clear goal that will put right a wrong the story names (to find, deliver, destroy, win, prove, free or persuade, whichever the story's central trouble calls for). The way is hard: each stage tests the hero and the companions they gather, the magic and the rules of the world are shown plainly when they matter, and reaching the goal has a price. The reader always knows what the hero is trying to reach, why, and what stands in the way. The ending reaches the goal, or its true meaning, at a cost.",
            phases: [
                p("The Charge", "Name the wrong that must be put right, give the hero the task and the deadline, and send them out.",
                  "Show the hero's ordinary world and the wrong in plain terms: who is hurt by it, and what the hero must do to put it right, with a reason it cannot wait. Say why the hero is the one who goes, and set out the first stage of the journey."),
                p("The Road", "Take the hero into unfamiliar country and give them companions and a first test.",
                  "Show the first stretch of the journey: a new place with its own rules. Add one or two companions, each introduced with what they can do and why they come along. Give the hero a first test that costs something and shows how magic or danger works in this world. Include a close call: the hero is in sudden physical danger (a slip off a ledge, a bridge giving way, a creature's lunge) and gets out by their own effort or someone else's, at a cost.",
                  long: "This story is long enough for two places on the road, each with its own test and its own new face."),
                p("The Company Tested", "Strain the group with a hard trial and a disagreement over what to do.",
                  "A trial tests the company's skills and trust, and a disagreement, a secret or a temptation divides them. Show what each companion wants. Make clear what the hero has learned about the goal and about whatever opposes them, and what it now costs to go on."),
                p("The Turn", "Change what the hero believed about the quest with a reversal, and take something from them.",
                  "A reversal changes the picture: the goal is not what the hero thought, a trusted person is not what they seemed, or the thing they carry is part of the danger. Its seeds were planted in earlier parts. The hero loses a companion, an item or their confidence. State plainly what has changed and what the hero now believes."),
                p("The Last Gate", "Bring the hero to the final obstacle and make them choose with everything at stake.",
                  "The hero reaches the place of the goal and faces the opposing force or the final trial. What decides it comes from what the hero has learned and the choices they have made, using only abilities, allies and rules already shown. The hero makes a choice with a real cost, and the goal is won, changed or lost for a stated reason. Make the danger physical and immediate: the hero or someone with them is caught in real peril, and is saved by a choice or a friend, at a cost."),
                p("The Homecoming", "Show what the quest changed and what it cost.",
                  "Show the wrong put right (or as near as the hero could get), what each companion gained or lost, and who the hero is now compared with the start. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .fantasyAwakening, category: .fantasy, name: "Awakening",
            summary: "The hero discovers a hidden power or heritage, learns to use it, and pays for it.",
            description: "An ordinary person discovers a hidden power, bloodline or destiny. The story follows them learning what it is, what it can do and what it costs, while someone who wants it or fears it closes in. The rules of the power are shown plainly and kept consistent, and the hero's growth comes from choices, not luck. The ending tests the hero's mastery against a choice that matters.",
            bestFor: ["Progression Fantasy"],
            phases: [
                p("The Spark", "Show the hero's ordinary life and the first sign that something is different.",
                  "Show who the hero is, what they want from an ordinary life, and the first strange event: a power that surfaces, an object that answers them, a stranger who recognizes them. State plainly what happened and what the hero fears it means."),
                p("The Truth", "Reveal what the power is and who knows about it.",
                  "Someone, or something found, explains the hidden power or heritage: what it is, what it can do, and the rules it follows. Say who else knows, who wants it, and what changes now that the hero knows. State the central problem as one connected line, as in your instructions."),
                p("The Teacher", "Give the hero a way to learn, and a first success and a first failure.",
                  "A mentor, a book, a rival or a hard lesson teaches the hero to use the power. Show it working in clear steps, one success that thrills and one failure that costs the hero something, such as a broken object, a lost chance or a friend's trust. Make the limit or price of the power clear. Include a close call: the hero is in sudden physical danger (a slip off a ledge, a bridge giving way, a creature's lunge) and gets out by their own effort or someone else's, at a cost.",
                  long: "This story is long enough for two lessons, the second harder than the first and involving someone the hero cares about."),
                p("The Price", "Make the power cost the hero something they love and bring the pursuer into the open.",
                  "The power takes something from the hero, from a person they love or from their old life (a friendship strained, a home left behind), without harming anyone, and the one who wants or fears it makes a move. A reversal changes what the hero thought about the power, the mentor or their own past, and its seeds were planted earlier. State plainly what has changed."),
                p("The Trial of Power", "Put the hero against the opposing force with the power at its limit.",
                  "The hero faces the pursuer or the danger in a clear confrontation, using what they have learned and only rules already shown. They must make a choice about how far to use the power, with a real cost, and what decides the outcome is that choice. Make the danger physical and immediate: the hero or someone with them is caught in real peril, and is saved by a choice or a friend, at a cost."),
                p("The New Self", "Show who the hero has become and what the power has made of their life.",
                  "Show how the hero's life, relationships and sense of self have changed, what they gave up, and what they chose to keep. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .fantasyRealmInPeril, category: .fantasy, name: "Realm in Peril",
            summary: "A kingdom or people under threat, a hero who rallies allies, a heavy setback, and a last stand.",
            description: "A dark force, an invader or a failing magic threatens a realm or a people the hero belongs to. The hero rallies allies, finds what the threat is really after, suffers a heavy setback and then makes the stand that decides the outcome. The reader always knows who is on which side, what the threat wants and what is lost if it wins. The danger is exciting but light: there are sieges, magic and close calls, but nobody is killed or seriously hurt on the page, anyone taken is found or freed, and the threat is beaten, outwitted or set free. The ending shows what was saved and what it cost.",
            notFor: ["Fairy Tale Fantasy", "Cozy Fantasy", "Magical Realism", "Urban Fantasy", "Portal Fantasy"],
            phases: [
                p("The Shadow Arrives", "Show the threat reaching the hero's home and what it wants.",
                  "Show the realm or people the hero belongs to, then the threat arriving: what it is, what it has already done and what it wants. Say plainly who the hero is in this place and why they cannot look away."),
                p("Gathering Allies", "Send the hero to win allies who each want something different.",
                  "The hero seeks help from two or three allies, groups or leaders, each introduced with what they can offer and what they want in return. Show why each is hard to win. Make clear what the threat needs and what the allies together could do.",
                  long: "This story is long enough for three allies, the last the least willing."),
                p("The First Stand", "Fight a first defense that shows what the threat can do.",
                  "A first clash shows the threat's strength and the allies' weakness. The hero wins something small and loses something that matters, such as a bridge, a banner or a stronghold, but no one is killed or hurt. The allies begin to quarrel or doubt. State what the hero now knows about how the threat can be beaten. Include a close call: the hero is in sudden physical danger (a slip off a ledge, a bridge giving way, a creature's lunge) and gets out by their own effort or someone else's, at a cost."),
                p("The Fall", "Hand the threat a big victory and strip the hero of what they relied on.",
                  "A reversal costs the hero a stronghold, a leader taken captive or a hope: a traitor, a hidden weakness, or the threat's true aim was not what everyone believed, with seeds planted earlier. The hero is at their lowest. State plainly what has been lost and what remains, and who has been taken and must be found."),
                p("The Last Stand", "Bring everyone left to the final battle and make the hero choose.",
                  "The hero and the remaining allies make the final stand. The outcome turns on what the hero learned earlier and on a choice that costs them something dear, using only allies, abilities and rules already shown. Make clear who is where and why each person fights. Make the danger physical and immediate: the hero or someone with them is caught in real peril, and is saved by a choice or a friend, at a cost."),
                p("The Dawn", "Show the realm after the fight, what was saved and what it cost.",
                  "Show what survives, anyone who was taken or scattered found and home, what was lost that can be rebuilt, and how the hero and their allies have changed. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .fantasyWonderTale, category: .fantasy, name: "The Wonder Tale",
            summary: "An outsider enters a strange, enchanted place, makes friends, breaks a rule, and finds their own way home.",
            description: "A hero crosses into an enchanted or strange place with its own odd rules, makes friends there, and finds that something in it needs mending. They break a rule by mistake, face the consequences, and use kindness and cleverness to put it right and find their way home. The tone is wonder rather than menace, the rules of the place are explained plainly as they come up, and the ending is warm.",
            onlyFor: ["Fairy Tale Fantasy", "Cozy Fantasy", "Portal Fantasy", "Magical Realism", "Urban Fantasy"],
            bestFor: ["Fairy Tale Fantasy", "Cozy Fantasy", "Portal Fantasy", "Magical Realism"],
            phases: [
                p("The Doorway", "Show the hero crossing into a place that works differently from home.",
                  "Show the hero's ordinary life and the doorway: a gate, a book, a path or a stranger that leads somewhere new. Describe the first wonder clearly and say what the hero wants to find out or fix."),
                p("A Strange New World", "Let the hero learn the odd rules of the place and meet their first friends.",
                  "Introduce the place's rules plainly, one or two at a time, and one or two friends or guides, each with who they are and why they help. State the central problem of the place as one connected line, as in your instructions."),
                p("The Trouble", "Show what is wrong in the place and how the hero's mistake makes it worse.",
                  "The hero finds what is out of balance in the place and breaks a rule by accident, which makes things worse and puts a friend at risk. Make clear what the rule was, why it mattered, and what has gone wrong. Include a small scare: the hero slips, tumbles or is startled by something in the place, and a friend helps them out."),
                p("The Unexpected Turn", "Change what the hero understood about the place, a friend or the trouble.",
                  "A reversal shows that something in the place was not what it seemed: the trouble has a gentle cause, a friend has been hiding something, or the rule had a different meaning. Its seeds were planted earlier. State plainly what the hero now understands."),
                p("The Mending", "Let the hero put things right with kindness and cleverness.",
                  "The hero uses what they have learned, and the help of friends, to mend what is wrong. What decides it is a choice that costs the hero something, such as a treasured object or a chance to stay, using only rules already shown. Let the final mending carry a moment of real risk that the hero and a friend get through together."),
                p("The Way Home", "Send the hero home changed and say what they take with them.",
                  "Show the goodbye, the journey home, and what the hero brings back, whether a memory, a token or a new way of seeing. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]

    // MARK: Science Fiction

    static let scienceFictionFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .sciFiAnomaly, category: .scienceFiction, name: "The Anomaly",
            summary: "Something unexplained appears. The hero works out what it is, and the truth is bigger than anyone thought.",
            description: "Something strange and unexplained appears: a signal, an object, a failing system, a person who should not exist. The hero studies it, forms theories, and finds that the truth is larger and more personal than anyone guessed. The science and the rules of the world are explained plainly, the reader can follow how each discovery leads to the next, and the ending forces a choice about what to do with the knowledge.",
            phases: [
                p("The Anomaly", "Show the strange thing, what it breaks, and why the hero must understand it.",
                  "Show the hero's world and work, then the anomaly: say plainly what it is, what it has done and why it matters to a named person. State the central problem as one connected line, as in your instructions."),
                p("First Theories", "Let the hero test the first explanation and be proven partly wrong.",
                  "The hero gathers evidence and tries an obvious explanation. Show the method in clear steps, a result that seems to confirm it, and a detail that does not fit. Introduce the people who help or obstruct, each with who they are and why they matter."),
                p("The Deeper Layer", "Reveal that the anomaly connects to something larger, and put the hero at risk.",
                  "A discovery shows the anomaly is part of something bigger: a system, a past event, another place. Someone with power wants it kept quiet or wants to use it. The hero pays a price for pushing on. Include a close call: the hero is in sudden physical danger (a failing airlock, a drifting pod, a collapsing corridor) and gets out by their own effort or someone else's, at a cost.",
                  long: "This story is long enough for a second discovery, more personal to the hero than the first."),
                p("The Turn", "Overturn the hero's understanding of what the anomaly is.",
                  "A reversal changes what the hero believed: the anomaly is not a threat but a message, a trap, a person or a consequence of something humans did. Its seeds were planted earlier. State plainly what it really is and what that means."),
                p("The Choice", "Force the hero to decide what to do with the truth.",
                  "The hero must choose between two costly options, such as telling the world or protecting it, helping the anomaly or stopping it. What decides it comes from what the hero has learned, using only science and rules already shown. Make the danger physical and immediate: the hero or someone with them is caught in real peril, and is saved by a choice or a friend, at a cost."),
                p("The Aftermath", "Show how the world and the hero are changed by the answer.",
                  "Show what happens because of the choice, what each important person gained or lost, and what the hero now believes. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .sciFiCrisisAboard, category: .scienceFiction, name: "Crisis Aboard",
            summary: "A ship, station or colony in trouble: failing systems, a ticking clock, and a community that must hold together.",
            description: "A closed community, such as a ship, a station or a colony, faces a failing system or an outside threat with a clock running. The hero works with and against the people around them to survive. The layout of the place, the resources and the deadline are explained plainly so the reader always knows who is where and what is running out. The danger is exciting but light: nobody the reader has come to know is killed or seriously hurt on the page, and anyone missing is found. The ending shows everyone safe and what the community gave up to hold together.",
            phases: [
                p("The Warning", "Show the community, the first failure and the clock that starts.",
                  "Show the place and the people the hero lives and works among, then the first sign of failure. Say plainly what is wrong, what happens if it is not fixed and by when. State the central problem as one connected line, as in your instructions."),
                p("The First Fix", "Let the hero attempt a repair and discover the problem is worse.",
                  "The hero and a small team try a fix. Show the steps clearly and the cost of the attempt. The result reveals the problem is larger or has another cause. Introduce the key people, each with their role and what they want."),
                p("Pressure", "Turn the community on itself as resources shrink and the clock runs down.",
                  "Supplies, power or time run short, and people disagree about who should lead and who gets what is left. A leader or a friend makes a harmful decision for understandable reasons. Keep the layout and the numbers clear. Include a close call: the hero is in sudden physical danger (a failing airlock, a drifting pod, a collapsing corridor) and gets out by their own effort or someone else's, at a cost.",
                  long: "This story is long enough for a second failure that forces a bitter trade-off."),
                p("The Turn", "Change what the hero thought was causing the crisis.",
                  "A reversal shows the true cause: sabotage, an old design flaw, a hidden agenda, or the threat is not what everyone assumed. Its seeds were planted earlier. State plainly what the cause is and what it means for the plan."),
                p("The Gamble", "Make the hero stake everything on a costly plan.",
                  "The hero leads a risky plan that uses what has been learned and only systems already shown. Something precious must be given up for it to work, such as cargo, power or a place, and the hero makes that choice knowingly. Everyone is saved. Make clear who does what, where and when. Make the danger physical and immediate: the hero or someone with them is caught in real peril, and is saved by a choice or a friend, at a cost."),
                p("Landfall", "Show everyone safe, what it cost, and how the community changes.",
                  "Show everyone accounted for and safe, what was given up, what the survivors owe one another, and what the hero has become. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .sciFiInventionsPrice, category: .scienceFiction, name: "The Invention's Price",
            summary: "A new technology or discovery changes everything. The hero sees its price and must decide what to do about it.",
            description: "A new technology, discovery or system promises to solve a real problem. The hero is close to it, uses it or helps build it, and slowly sees what it costs people. The story asks what the world is willing to pay for the benefit, and the hero must act. The technology's rules are explained plainly, and its costs are shown in the lives of named people.",
            phases: [
                p("The Promise", "Show the problem the technology solves and why the hero believes in it.",
                  "Show the world's problem and a named person who suffers from it, then the technology or discovery that promises a cure. Say plainly how it works in a sentence or two and what the hero's part in it is. State the central problem as one connected line, as in your instructions."),
                p("The Rollout", "Show it working and the first benefits, and plant the first sign of cost.",
                  "The technology succeeds in public and the hero is rewarded. Show the benefits in a person's life. Introduce the people who profit, who doubt and who are quietly harmed, each with who they are and what they want, and plant one small sign that something is wrong."),
                p("The Cost", "Show who is paying and make it personal to the hero.",
                  "The hero sees the cost: a person, a group or a freedom is being damaged, and the evidence is clear. Someone who knew tries to explain it away. The hero loses something personal by looking closer. Include a close call: the hero is in sudden physical danger (a machine failing, a collapsing walkway, a runaway system) and gets out by their own effort or someone else's, at a cost.",
                  long: "This story is long enough for a second cost that is worse than the first and touches the hero directly."),
                p("The Turn", "Overturn the hero's understanding of who built this and why.",
                  "A reversal changes the picture: the cost was intended, a trusted person hid it, or the technology's real purpose is different from the stated one. Its seeds were planted earlier. State plainly what the hero now knows."),
                p("The Reckoning", "Make the hero act, whatever it costs them.",
                  "The hero chooses to expose, stop, change or take control of the technology, against someone with power. The choice costs them something, and what decides the outcome comes from what they learned, using only rules already shown. Make the danger physical and immediate: the hero or someone with them is caught in real peril, and is saved by a choice or a friend, at a cost."),
                p("What Remains", "Show the world after the choice and what the hero owns of it.",
                  "Show what changed for the people harmed and helped, what the technology becomes, and the hero's place in it. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .sciFiFirstEncounter, category: .scienceFiction, name: "The Encounter",
            summary: "The hero meets an alien species or culture, each side misreads the other's intentions, and understanding is won in the end.",
            description: "The hero meets an alien species or an unfamiliar culture. Each side misreads the other's intentions, a well-meant act looks like a threat, and the danger of a clash grows. The reader always knows what each side did, what each side believed and why, so the misunderstanding is clear even when the characters cannot see it. The other side is never a cartoon villain: it has its own reasons, ways of communicating and fears. The hero's effort and a costly choice bring understanding by the end.",
            bestFor: ["First Contact", "Alien Invasion"],
            phases: [
                p("The Contact", "Show the other species or culture arriving, what each side sees, and why the hero is the one who meets them.",
                  "Show the hero's world and work, then the first contact. Describe plainly what the other side looks like, does and seems to want, and what the hero's own side fears or hopes. Say why the hero is the one at the meeting. State the central problem as one connected line, as in your instructions."),
                p("Crossed Signals", "Let each side misread the other and show what each believes the other wants.",
                  "Show how the two sides try to communicate, the method and its limits, and one clear misreading on each side. Introduce the people on the hero's side who push for trust or for caution, each with who they are and what they want. State what the hero understands so far.",
                  long: "This story is long enough for a second attempt at communication that goes further, and goes wrong in a new way."),
                p("The Misunderstanding Deepens", "Turn a well-meant act into an apparent threat and raise the danger of a clash.",
                  "A well-meant act by one side looks like an attack or an insult to the other. Show both sides' reactions and what each now believes. Someone with power on the hero's side moves toward force, and the hero loses trust or standing for urging patience. Include a close call: the hero is in sudden physical danger (a failing airlock, a drifting pod, a collapsing corridor) and gets out by their own effort or someone else's, at a cost."),
                p("The Turn", "Reveal what the other side really meant and what the hero's own side got wrong.",
                  "A reversal changes the picture: the act the hero's side feared was a gesture of peace, a need or a warning, and something the hero's side did was the real offence. Its seeds were planted earlier. State plainly what each side meant and how the misunderstanding arose."),
                p("Common Ground", "Make the hero find a way to be understood, at a risk.",
                  "The hero finds a way to communicate what each side needs to know, using only methods, objects and knowledge already shown. The hero makes a costly choice, such as standing between the two sides or giving up something their own side values. Make the danger physical and immediate: the hero or someone with them is caught in real peril, and is saved by a choice or a friend, at a cost."),
                p("A New Understanding", "Show what the two sides are to each other now and what each learned.",
                  "Show how the misunderstanding is resolved, what each side gives and gets, and what the hero's own people now believe. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .sciFiOutOfTheAshes, category: .scienceFiction, name: "Out of the Ashes",
            summary: "After a cataclysm, the hero and the survivors find a way to live, rebuild and thrive.",
            description: "A cataclysm has struck, such as a war, a plague, a collapse or a disaster from the sky, and the hero is among the survivors. The story follows them finding each other, meeting their first needs, building something new and defending it, so that a society grows out of the wreck. Nobody the reader has come to know is killed on the page, and anyone missing is found. It is hopeful and practical: the reader always knows what was lost, what is left, who is in the group and what each person can do. The ending shows a community that is thriving and what it kept from the old world, at a price.",
            bestFor: ["Post-Apocalyptic", "Dystopian", "Climate Fiction (Cli-Fi)", "Utopian", "Solarpunk"],
            phases: [
                p("The Day After", "Show what the cataclysm left and what the hero must do first to live.",
                  "Say plainly what happened, what is gone and what remains, and show the hero's first hours or days: water, shelter, safety. Show who they are and who they hope to find. State the central problem as one connected line, as in your instructions."),
                p("The Gathering", "Bring the survivors together and show what each can offer and what each wants.",
                  "The hero finds or joins other survivors. Introduce two or three at a time, each with who they are, what they can do and what they want. Show the first quarrel over what to do and who decides.",
                  long: "This story is long enough for a second group of survivors, with different needs and a different idea of the future."),
                p("First Foundations", "Let the hero help build food, shelter and rules and face the first hard cost.",
                  "The group builds something real: shelter, a food supply, a rule for sharing. Show the steps clearly. A hard choice, such as who gets what or who is left out, costs the hero something and shows what kind of community this will be. Include a close call: the hero is in sudden physical danger (a collapsing wall, a sinking floor, a flash flood) and gets out by their own effort or someone else's, at a cost."),
                p("The Turn", "Overturn what the survivors believed about the cause, a leader or the way forward.",
                  "A reversal changes the picture: the cataclysm was not what they thought, a leader has been hiding something, or the plan they trusted will not work and another is needed. Its seeds were planted earlier. State plainly what has changed."),
                p("The Test", "Face the community's greatest threat with its own strengths.",
                  "A threat comes from outside, such as raiders, a failing harvest or a storm, or from within, such as a split. The hero and the community meet it with the skills and the rules they have built, and the hero makes a choice with a real cost. Make the danger physical and immediate: the hero or someone with them is caught in real peril, and is saved by a choice or a friend, at a cost."),
                p("A New Dawn", "Show the community thriving and what it kept from the old world.",
                  "Show what the community has become, who is in it, what it has kept and what it has let go, and the hero's place in it. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]

    // MARK: Thriller
    //
    // Thrillers here are fast and fun, not grim: nobody is killed or seriously hurt on the page, anyone who goes missing is
    // found safe, the people causing the trouble are outwitted or caught, and each ending is warm. The same rule is stated
    // once in the prompt (`MysteryFlowPromptText.lightEndingLine`).

    static let thrillerFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .thrillerChase, category: .thriller, name: "The Chase",
            summary: "The hero is hunted and has to reach safety, or the proof, before time runs out, and outwits the hunters.",
            description: "The hero is hunted by people who are stronger, better informed and determined. They have something the hunters want or know something the hunters must hide, and they must get it to safety or prove it by a deadline. The story is fast and clear: the reader always knows where the hero is, who is after them and what happens if they fail. This is a tense, fun thriller, not a grim one: nobody is killed or seriously hurt on the page, and the hunters are outwitted and caught rather than beaten bloody. The ending is a final escape or confrontation that costs the hero something dear but not lasting.",
            notFor: ["Psychological Thriller", "Domestic Thriller"],
            phases: [
                p("The Trigger", "Put the hero in danger and show what the hunters want.",
                  "Open with the hero suddenly in danger. Say plainly what they have or know, who is after them and why, and what happens if the hunters get it. State the central problem and the deadline as one connected line, as in your instructions."),
                p("On the Run", "Send the hero running and show they cannot trust the usual help.",
                  "The hero escapes and learns the hunters' reach. A usual source of help fails or turns out to be compromised. Introduce at most one helper and one hunter in detail, each with who they are and what they want."),
                p("Closing Net", "Tighten the pursuit and cost the hero something precious.",
                  "The hunters close in and the hero loses a safe place, a tool or a prized possession. Show clearly where the hero is and where the hunters are. The hero finds out one new fact about what the hunters really want.",
                  long: "This story is long enough for a second near capture, closer than the first, from which the hero escapes by wit."),
                p("The Reversal", "Change what the hero believed about the hunters or their ally.",
                  "A reversal changes the picture: the helper is not what they seemed, the hunters want something else, or the hero has been led somewhere on purpose. Its seeds were planted earlier. State plainly what has changed and what the hero will do about it."),
                p("The Last Run", "Send the hero toward safety or proof against the final barrier.",
                  "The hero makes a last attempt to reach safety or deliver the proof by the deadline, using only skills, places and allies already shown. The hunters make a final move, and the hero outwits them with a choice that costs something. Nobody is hurt."),
                p("Safe, Changed", "Show the hero safe, the hunters stopped and what the escape cost.",
                  "Show what the hero reached, the hunters caught or no longer a threat, those who helped safe, and what the hero lost or learned, such as a keepsake, a habit or an illusion. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .thrillerConspiracy, category: .thriller, name: "The Conspiracy",
            summary: "The hero finds something that powerful people will do anything to hide, and must decide whom to trust.",
            description: "The hero stumbles on evidence that something is being hidden by people with power. As they dig, each answer raises a bigger question and each ally might be an enemy. The reader always knows what the hero knows, what the conspirators are hiding and why it matters to ordinary people. This is a clever, tense thriller, not a grim one: the conspirators use secrecy, pressure and tricks, never violence, and nobody is killed or seriously hurt on the page. The ending exposes the truth, the people responsible are held to account, and it costs the hero something.",
            bestFor: ["Political Thriller", "Espionage / Spy Thriller", "Conspiracy Thriller"],
            phases: [
                p("The Discovery", "Show the hero finding something that does not add up, and why it matters.",
                  "The hero finds a document, a pattern or a lie that does not add up. Say plainly what is wrong and who could be hurt. State the central problem as one connected line, as in your instructions."),
                p("Pulling the Thread", "Let the hero dig and discover they are being watched.",
                  "The hero asks questions and gets answers that are too smooth. Someone warns them off. Introduce the people around the hero, each with who they are and what they want, including a possible ally."),
                p("Who Can Be Trusted", "Betray the hero's trust and cost them a source.",
                  "A source is frightened into silence, or a friend turns out to have been reporting on the hero. The hero learns the conspiracy's size and one of its members. Keep it clear who works for whom.",
                  long: "This story is long enough for a second betrayal, more personal than the first."),
                p("The Turn", "Overturn what the hero believed the conspiracy was.",
                  "A reversal changes the picture: the person who seemed the enemy is an ally, the real aim is different, or the hero has been used. Its seeds were planted earlier. State plainly what the hero now understands."),
                p("The Exposure", "Make the hero risk everything to bring it into the open.",
                  "The hero prepares to expose the truth. The conspirators try to stop the hero with threats, lawyers and tricks, never violence. What decides it comes from evidence and allies already shown, and the hero makes a choice with a real cost."),
                p("The Fallout", "Show what came out, who was held to account and what it cost the hero.",
                  "Show who was exposed and held to account, who was helped, and what the hero lost or kept. Say plainly what happens to each person responsible: charged, under investigation, removed from power or forced to resign, even if it happens offstage. Be honest about what remains unfixed. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .thrillerCountdown, category: .thriller, name: "Countdown",
            summary: "A specific disaster is coming, and the hero has hours to stop it.",
            description: "A specific disaster will happen at a known time unless the hero stops it. The story is a race: every part brings the clock nearer, each obstacle costs time, and the reader always knows the time left, what must be done and who is in the way. This is a tense, fun thriller, not a grim one: the disaster is one that can be stopped before anyone is hurt, and nobody is killed or seriously hurt on the page. The ending is a last-moment success that saves everyone, and it costs the hero something.",
            phases: [
                p("The Clock Starts", "Set the disaster, the deadline and the hero's part in stopping it.",
                  "Say plainly what will happen, to whom, and by when. Show why the hero is the one who can act. State the central problem and the deadline as one connected line, as in your instructions."),
                p("First Obstacle", "Cost the hero time with the first plan and the first failure.",
                  "The hero starts the plan and hits an obstacle that eats time. Introduce the team or the one ally, each with their role. Keep a running sense of how much time is left."),
                p("Lost Time", "Make a bad decision or a betrayal cost the hero most of their margin.",
                  "A mistake, a missing piece or a hidden enemy puts the hero far behind. Show the clock and what is now needed to catch up. The hero makes a hard choice about what to give up.",
                  long: "This story is long enough for a second setback that forces a smaller, riskier plan."),
                p("The Turn", "Change what the hero thought the disaster was or who is behind it.",
                  "A reversal changes the picture: the target is not the one expected, the threat has a second part, or the person behind it is someone close. Its seeds were planted earlier. State plainly what changed and how much time is left."),
                p("Zero Hour", "Make the hero act in the last minutes with everything at stake.",
                  "The hero makes the final attempt at the place and moment of the disaster, using only people, tools and skills already shown. Make clear who does what, where and when. The hero makes a costly choice and finds a way that saves everyone."),
                p("After the Clock", "Show the disaster stopped, everyone safe and what the hero carries.",
                  "Show the result of the final attempt, everyone safe, what it cost the hero, such as a treasured thing, a tested friendship or a secret given up, and what the hero carries. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .thrillerClosingIn, category: .thriller, name: "Closing In",
            summary: "Something is wrong close to home, and the hero is not sure whom to believe, including themselves.",
            description: "The danger seems close and personal: a partner, a family member, a neighbor or the hero's own memory. The hero senses something wrong, others dismiss it, and the evidence points two ways. The reader always knows what the hero has seen and what they have been told, and the unease grows from facts, not fog. This is an uneasy, gripping story, not a grim one: nobody is seriously hurt on the page, and the truth turns out to be smaller and more human than it seemed. The ending reveals the truth plainly, mends what was strained, and costs the hero something.",
            onlyFor: ["Psychological Thriller", "Domestic Thriller"],
            bestFor: ["Psychological Thriller", "Domestic Thriller"],
            phases: [
                p("A Small Wrongness", "Show the hero's ordinary life and the first thing that is off.",
                  "Show the hero's ordinary life and the people in it, then the first small thing that is off. State the central problem as one connected line, as in your instructions."),
                p("Doubt", "Let the hero test the feeling and meet doubt from the people closest to them.",
                  "The hero checks the feeling against facts and gets dismissed or gently doubted. Introduce the people closest to the hero, each with who they are and what they want, keeping it clear what the hero has seen.",
                  long: "This story is long enough for a second small wrongness that makes the first harder to explain away."),
                p("The Proof That Is Not", "Offer evidence that points the wrong way and strain a relationship.",
                  "The hero finds evidence that seems to point at someone they love, which is wrong, and it strains a relationship. Make clear what the evidence is and why it misleads."),
                p("The Turn", "Overturn what the hero thought was happening and who was behind it.",
                  "A reversal changes the picture: the cause is not who or what the hero thought, and is smaller and more human than it seemed. Its seeds were planted earlier. State plainly what has changed."),
                p("The Confrontation", "Bring the hero face to face with the truth in a clear, tense scene.",
                  "The hero faces the truth in one clear scene, using only what has been learned and shown. It is tense, but nobody is hurt, and the hero makes a choice with a real cost."),
                p("Mended", "Show the truth settled, what is mended and what the hero keeps.",
                  "Show the truth out in the open, the relationships mended, and what the hero keeps and has let go. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]

    // MARK: Horror
    //
    // Horror here is spooky, not grim: nobody is killed on the page, anyone who vanishes or seems lost is found safe by the
    // end, the threat is understood, outwitted or set free, and each ending is warm. The same rule is stated once in the
    // prompt for every Horror story (`MysteryFlowPromptText.horrorLine`).

    static let horrorFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .horrorHaunting, category: .horror, name: "The Haunting",
            summary: "A place or object with a mysterious past, strange events that grow, and a lonely presence the hero helps to rest.",
            description: "A place or an object has a mysterious past. The hero arrives, strange events begin small and grow, and the hero learns what happened there and what the presence wants. This is a spooky story, not a grim one: the dread comes from clear, specific detail and never from gore or cruelty, nobody is killed or truly harmed, and the presence is lonely, wronged or trying to be heard rather than evil. The reader always knows what the hero has seen and what it might mean. The ending sets right what was wrong and lets the presence rest, warmly, at a small cost to the hero.",
            bestFor: ["Haunted House", "Supernatural Horror", "Gothic Horror", "Folk Horror", "Occult Horror"],
            phases: [
                p("Arrival", "Bring the hero to the place and show the first thing that is not right.",
                  "Show why the hero is here, who is with them and what they hope for. Describe the place clearly, then one small wrong thing. State the central problem as one connected line, as in your instructions."),
                p("The Signs", "Grow the strange events and show who notices and who denies it.",
                  "Strange events repeat and get stronger, but they stay spooky and never harmful. The hero tells someone and is doubted, or finds that someone else saw it too. Introduce the other people present, each with who they are and what they want or hide."),
                p("The Past", "Uncover what happened here and what the presence is trying to say.",
                  "The hero finds the history: who lived here, what happened to them and why they are not at rest. Show how each discovery explains an earlier sign. The presence begins to reach for the hero, in a way that is more urgent than frightening.",
                  long: "This story is long enough for a second layer of the past that makes the first explanation wrong."),
                p("The Turn", "Overturn what the hero thought the presence was and show what it needs.",
                  "A reversal changes the picture: the presence is not a threat, it has been trying to warn, to ask for help or to guard something, or a living person is part of it, or the hero is connected to the past. Its seeds were planted earlier. State plainly what the hero now understands and what the presence needs."),
                p("Setting It Right", "Make the hero give the presence what it needs, with courage and at a small cost.",
                  "The hero faces the presence in a clear scene, using only what has been learned and shown, and does what it needs: finds a lost thing, tells a truth, forgives or puts a wrong right. It costs the hero something real but small, such as a comfort, a keepsake or a long-held fear. No one is harmed."),
                p("Peace", "Show the presence at rest, everyone safe and what the hero keeps.",
                  "Show the presence at rest, the place at peace, everyone safe and what the hero gained. One last gentle, specific detail may hint that something kind remains. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .horrorSiege, category: .horror, name: "Under Siege",
            summary: "A group trapped by something strange, with people vanishing one by one, until dawn brings everyone back.",
            description: "A small group is trapped by something strange they cannot easily escape: a creature, a storm, a fog or a haunted place. One by one, people vanish. The hero must work out what the threat is and where the missing people have gone, while the group frays and shrinks. This is a spooky story, not a grim one: nobody is killed on the page, there are no bodies and no gore, and the missing are alive and are found, safe, by the end. The reader always knows where everyone was last seen, what is left to work with and what the threat has done. The ending brings everyone back and ends the threat or makes peace with it, at a cost to the hero.",
            bestFor: ["Monster Horror", "Zombie", "Survival Horror", "Werewolf", "Vampire"],
            phases: [
                p("Trapped", "Gather the group and show the threat and why they cannot leave.",
                  "Show who is here, why they are together and what each wants. Show the threat's first appearance and why leaving is not possible. State the central problem as one connected line, as in your instructions."),
                p("The First to Vanish", "Show the threat taking the first person away and what the group tries first.",
                  "The threat takes the first person away: they vanish without any harm shown, leaving one odd trace. The group argues about what to do. Show clearly where everyone was, what the threat can and cannot do, and what is left to work with."),
                p("Splintering", "Turn the group on itself and cost the hero a close ally.",
                  "Fear and loss split the group: someone hides something, someone breaks the plan, someone chooses themselves. The hero's close ally vanishes. The hero learns one rule of the threat and finds a first quiet sign that the missing are alive, such as a voice, a note or a warm place.",
                  long: "This story is long enough for a second break in the group, harder than the first, and a second quiet sign that the missing are alive."),
                p("The Turn", "Overturn what the group believed about the threat and where the missing are.",
                  "A reversal changes the picture: the missing are not lost but kept somewhere safe, and the threat has a reason, such as loneliness, a need or a misunderstanding. Its seeds were planted earlier. State plainly where the missing are and what the threat wants."),
                p("Until Dawn", "Make the hero lead the last plan to bring everyone back.",
                  "The survivors try one plan using only things already shown, to reach the missing and end the threat or satisfy it. Make clear who does what and where. The hero makes a choice with a real cost, such as giving up a safe place or a keepsake or going in first, to give the others a chance. Nobody dies."),
                p("Daybreak", "Show everyone found and safe, and what they carry out with them.",
                  "Show the missing found, the group reunited and the threat ended or at peace, and how the hero and the group are closer or wiser. Keep the ending warm. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .horrorDescent, category: .horror, name: "The Descent",
            summary: "A hero's obsession, curse or bargain pulls them into something strange, until they choose to stop and get back what they lost.",
            description: "A hero is drawn deeper into something strange by their own obsession, a curse, a bargain or a secret. Each step looks reasonable and costs more than the last, and the world around the hero grows odd. This is a spooky story, not a grim one: what is lost is taken away, not destroyed, nobody is truly harmed, and everything can be got back. The reader always understands what the hero wants, what it is costing them and what the strangeness really is. The ending is the hero's choice to stop, and it is rewarded: what was taken comes back, at the price of the thing the hero wanted.",
            bestFor: ["Psychological Horror", "Body Horror", "Existential Horror", "Cosmic Horror", "Lovecraftian", "Weird Horror"],
            phases: [
                p("The Want", "Show what the hero wants badly enough to cross a line.",
                  "Show the hero's life, what they lack or lost, and the first step toward getting it: a bargain, a book, a place, a person. State the central problem as one connected line, as in your instructions."),
                p("The First Step", "Give the hero the first reward and the first sign of its cost.",
                  "The hero gets some of what they wanted and it is good. Plant a small price that the hero explains away. Introduce the people who see the change, each with who they are to the hero.",
                  long: "This story is long enough for two steps, each with a larger reward and a larger cost."),
                p("Deeper", "Raise the price and push away the people who care.",
                  "The cost grows and falls on people the hero loves, in ways that are troubling but not permanent: they fade, forget, drift or go missing. The hero hides what is happening and chooses the want over a person. Things in the world around them become strange in ways the hero cannot ignore."),
                p("The Turn", "Overturn what the hero thought the bargain really was.",
                  "A reversal changes the picture: the thing that gave the reward was only borrowing it, the cost was a test, or the people the hero lost are safe and waiting. Its seeds were planted earlier. State plainly what the hero understands and that everything can be got back."),
                p("The Choice", "Force the hero to choose to stop, and give up what they wanted.",
                  "The hero faces the thing they have been feeding and chooses the people they love over what they wanted. What decides it is that choice, made at a real cost, using only rules already shown: the hero gives up the want itself."),
                p("What Was Given Back", "Show what returns, what the hero keeps and what they learned.",
                  "Show everything that was taken coming back, the people safe and the hero wiser. The thing that pulled them no longer follows. Keep the ending warm, with one small wry or gentle detail. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .horrorCursedObject, category: .horror, name: "The Cursed Object",
            summary: "Something passed from person to person brings mishaps to each owner, and the hero must learn its rule and end the chain.",
            description: "An object, such as a ring, a doll, a tape, a mirror or a house key, comes into the hero's hands, and bad luck follows it. It has a rule: it wants something, it takes something, or it can only be rid of in one way. The hero works out the rule by learning what happened to the people who owned it before. This is a spooky story, not a grim one: the misfortunes are strange mishaps and losses, never deaths, and the earlier owners are found or helped by the end. The reader always knows what the object is, who has it, what it has done and what the rule seems to be, and the dread comes from specific, clear events rather than gore. The ending breaks the curse, at a small cost to the hero.",
            bestFor: ["Folk-Curse Horror", "Analog Horror"],
            phases: [
                p("The Find", "Show the hero getting the object and the first mishap that follows.",
                  "Say plainly what the object is, how the hero comes to own it and why they keep it. Show one small, specific mishap soon after, which the hero explains away. State the central problem as one connected line, as in your instructions."),
                p("The Pattern", "Let the mishaps grow and show the hero noticing they follow the object.",
                  "The mishaps get bigger and start to touch people the hero loves, but they stay strange rather than harmful. The hero tests the object, or tries to give it away, and the pattern becomes clear. Introduce the other people involved, each with who they are and what they want or doubt.",
                  long: "This story is long enough for a first attempt to get rid of the object that fails in a way that makes things worse."),
                p("The Owners Before", "Uncover who owned it before and what became of them.",
                  "The hero traces the object's past owners and learns what each one did and what happened to them: a lost fortune, a lost friend, a missing year, but all of them alive and findable. Show how each discovery explains an earlier mishap and points to the rule: what the object wants or what ends it. State the rule as far as the hero understands it."),
                p("The Turn", "Overturn what the hero thought the object wanted or how it could be ended.",
                  "A reversal changes the picture: the way the hero believed the curse could end is a trap, the object wants something else, or one of the earlier owners did something the hero has repeated. Its seeds were planted earlier. State plainly what the hero now understands."),
                p("Breaking the Chain", "Make the hero try to end the curse, at a cost.",
                  "The hero makes a deliberate attempt to end the curse, using only the rule and the clues already shown. The object fights back, and the hero chooses between two costly options and takes the one that does not pass the trouble to someone else, such as giving up something they treasure. Nobody is harmed."),
                p("Free at Last", "Show the curse lifted, the earlier owners helped and where the object rests.",
                  "Show the curse lifted, what the earlier owners lost returned or found, and where the object is now: laid to rest, harmless or kept safe. End on one last specific, gentle detail. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]
}
