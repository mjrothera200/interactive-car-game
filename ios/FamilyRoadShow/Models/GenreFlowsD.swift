import Foundation

// Genre flows, part D: War & Military, Young Adult / Coming-of-Age, Children's. See GenreFlowLibrary.swift.

extension GenreFlowLibrary {

    // MARK: War & Military
    //
    // War stories here are about courage, comradeship and hope, not cruelty: bullets fly overhead and shells burst nearby, but nobody is
    // shot or hit on the page, there is no graphic violence, nobody the reader has come to know is killed, anyone who is lost or cut off is found or comes home, and each ending is warm. The same rule
    // is stated once in the prompt (`MysteryFlowPromptText.lightEndingLine`).

    static let warFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .warMission, category: .warAndMilitary, name: "The Mission",
            summary: "A team, a dangerous objective, a plan that breaks on contact, and what it takes to finish and bring everyone home.",
            description: "A small unit is given a dangerous objective with a deadline. The plan is clear, the unit's people are distinct, and the plan breaks on contact with the enemy and with the unit's own mistakes. The reader always knows the objective, the map, who is where and what the unit has left, and the tension comes from troop movements, positions and strategy, with bullets overhead and explosions nearby. This story is about courage and teamwork, not cruelty: nobody is shot on the page, there is no graphic violence, nobody in the unit is killed, and anyone cut off from the unit is found. The ending is the objective met and everyone home, and what it cost.",
            phases: [
                p("The Orders", "Give the unit its objective, its deadline and its reasons.",
                  "Show the hero, the unit and the commander who gives the orders. Say plainly what the objective is, why it matters to named people, and by when. State the central problem as one connected line, as in your instructions."),
                p("The Unit", "Show who is in the unit and what each person brings and fears.",
                  "Introduce the key members, three at most in a part, each with their role, what they want and one thing that could go wrong. Lay out the plan in clear steps and the ground it crosses."),
                p("Contact", "Let the plan meet the enemy and break.",
                  "The first clash, with bullets overhead and explosions nearby, costs the unit time, a piece of equipment or a person who is cut off from the others but not harmed. No one is shot. Show clearly who is where and what has changed. The hero has to improvise.",
                  long: "This story is long enough for a second clash that forces a new route and a harder choice."),
                p("The Turn", "Change what the unit believed about the objective or the enemy.",
                  "A reversal changes the picture: the objective is not what the orders said, the information was wrong, or someone in the chain has an agenda. Its seeds were planted earlier. State plainly what has changed."),
                p("The Objective", "Bring the unit to the objective and make the hero choose.",
                  "The unit attempts the objective with what is left, using only skills and tools already shown. The hero must choose between the objective and the people, and finds a way that costs them something but saves both."),
                p("Roll Call", "Show everyone accounted for and what the mission was worth.",
                  "Show everyone accounted for and home, those who were cut off found, what the mission achieved, and what the hero carries. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .warSoldiersWar, category: .warAndMilitary, name: "A Soldier's War",
            summary: "A new recruit's war: the first battle, the comrades, the hard days, and the person who comes home.",
            description: "A young person joins up, learns what soldiering is, bonds with the people around them, is separated from some of them and is changed. The story follows courage and friendship more than strategy, and always says plainly where and when it is, who is who and what each person wants. There is no graphic violence, and nobody the reader has come to know is killed on the page. The ending shows who the hero is after, and everyone comes home.",
            bestFor: ["Anti-War", "Soldier Drama"],
            phases: [
                p("Enlisting", "Show why the hero joins and what they expect.",
                  "Show the hero's life before, why they go and who they leave. Say plainly where and when it is. State the central problem as one connected line, as in your instructions."),
                p("The Unit", "Show the training and the people who become the hero's comrades.",
                  "Introduce the hero's comrades and sergeant, three at most in a part, each with who they are and what they want. Show the first hard lesson."),
                p("First Battle", "Put the hero in their first action and show what it does to them.",
                  "Show the battle clearly without gore: where, who and what happens, with bullets overhead and shells bursting nearby, and no one hit. The hero is afraid, does one brave or one foolish thing, and someone is shaken, bruised or cut off and is not lost for good.",
                  long: "This story is long enough for a second action, after which the hero is no longer the same person."),
                p("The Turn", "Change what the hero believed about the war, a leader or a friend.",
                  "A reversal changes the picture: an order is wrong, a friend falters, or what the hero believed about why they fight no longer holds. Its seeds were planted earlier. State plainly what has changed."),
                p("The Breaking Point", "Bring the hero to the hardest day.",
                  "The hero faces the hardest moment of the war and must choose between duty and a person. Show what they do, what it costs them, and how everyone survives."),
                p("Coming Home", "Show everyone coming home and who the hero is now.",
                  "Show everyone back, what the hero carries, what they tell and do not tell, and how the people at home see them. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .warBehindTheLines, category: .warAndMilitary, name: "Behind the Lines",
            summary: "Civilians and resisters living under occupation or at the edge of the war, hiding, helping and choosing.",
            description: "The war comes to the hero's home. Under occupation, in a besieged town or on the home front, the hero must decide what to risk to hide a person, carry a message or simply survive. The reader always knows who is on which side, what the hero is hiding and what discovery would cost. This story is about courage and kindness, not cruelty: there is no graphic violence, nobody the reader has come to know is killed on the page, and anyone taken away is found. The ending shows what they saved, and everyone is reunited.",
            bestFor: ["Resistance", "Home-Front Drama", "Espionage"],
            phases: [
                p("The Occupation", "Show the hero's home as the war changes it.",
                  "Show the place, the people the hero loves and the new rules and dangers. Say plainly what the hero is asked to do or decides to do. State the central problem as one connected line, as in your instructions."),
                p("A Secret to Keep", "Give the hero something to hide and someone to trust.",
                  "The hero takes on a secret: a hidden person, a message or a supply. Introduce the one or two people who help, and the one who watches, each with who they are and what they want."),
                p("Close Calls", "Raise the danger and the price of each small act.",
                  "An inspection, an informer or a shortage nearly exposes the hero. A neighbor loses a home or a freedom for a time because of the hero's choice.",
                  long: "This story is long enough for a second close call that separates the hero from a person they love, who is found again."),
                p("The Turn", "Change what the hero believed about a helper, an enemy or the secret.",
                  "A reversal changes the picture: a trusted person is an informer, an enemy officer offers an unexpected favor, or the secret is more than it appeared. Its seeds were planted earlier. State plainly what has changed."),
                p("The Night It Breaks", "Bring the danger to its worst night.",
                  "The hero must act: hide, flee or reveal themselves. Use only people, places and skills already shown. They choose whom to save, find a way to save everyone, and it costs them something."),
                p("Liberation", "Show what the end of the war brings and everyone found.",
                  "Show those who were taken or scattered found, what the hero did and did not do, and how they live with it. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .warLongWayBack, category: .warAndMilitary, name: "The Long Way Back",
            summary: "A few people cut off far from their lines, with one clear route home across hard country and the strangers who help.",
            description: "A small group is cut off from their lines by weather, a broken plan or a lost position, and has one clear route home. The reader always knows where they are, how far home is, what supplies they have left and who is with them. The danger is the country, the weather, hunger and being seen, and the group gets past it with wit, teamwork and the kindness of strangers. This story is about courage and hope, not cruelty: there is no graphic violence, nobody the reader has come to know is killed on the page, and anyone hurt is cared for. The ending is everyone home.",
            bestFor: ["Battlefield Survival", "Military SF"],
            phases: [
                p("Cut Off", "Show the group cut off and name the route home.",
                  "Show the hero, the few people with them and what has just gone wrong. Say plainly where they are, where home is and how far, and what they carry. State the central problem as one connected line, as in your instructions."),
                p("The Route", "Lay out the way home and who is in the group.",
                  "Introduce each person, three at most in a part, with their skill, what they want and one thing that could go wrong. Lay out the route in clear stages and the first obstacle on it."),
                p("Hard Ground", "Put the group through the country and what it costs them.",
                  "Weather, terrain, hunger or a patrol they must avoid slows the group and strains them. Someone is hurt lightly and carried or cared for. The hero improvises with what the group has, and the reader always knows where they are on the route.",
                  long: "This story is long enough for a second stage of the route, with a stranger who helps and a hard choice about which way to go."),
                p("The Turn", "Change what the group believed about the route or the way home.",
                  "A reversal changes the picture: the way home is closed, a stranger is not who they seemed, or the lines they are heading for have moved. Its seeds were planted earlier. State plainly what has changed."),
                p("The Last Line", "Bring the group to the last obstacle between them and home.",
                  "The group faces the final stretch, such as a river, a pass or the line itself. The hero must choose between the fast way and the safe way for everyone, using only skills and things already shown. It costs them something and everyone gets through."),
                p("Home Again", "Show everyone home and what the way back made of them.",
                  "Show everyone accounted for and home, the strangers who helped thanked, and what the hero carries. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]

    // MARK: Young Adult / Coming-of-Age

    static let youngAdultFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .youngAdultFindingPlace, category: .youngAdult, name: "Finding Your Place",
            summary: "A new school or town, a hard start, and a hero who learns who their people are.",
            description: "A hero is new to a place, a school or a group, and feels like an outsider. They make a friend, an enemy and a mistake, lose their footing and find out who they are and who their people are. The reader always knows who is who, what the hero wants and what each choice costs socially. The tone is honest, specific and kind.",
            bestFor: ["School/Boarding School"],
            phases: [
                p("The New Place", "Show the hero arriving and what they are afraid of.",
                  "Show the hero, why they are new, and what they want from this place. Introduce the first one or two people, each with who they are and how they treat the hero. State the central problem as one connected line, as in your instructions."),
                p("Trying to Fit", "Show the hero trying out versions of themselves.",
                  "The hero tries to fit in a group or pretend to be someone. Introduce the group, the rival and a quieter friend, each with who they are and what they want."),
                p("The Mistake", "Let the hero do something they regret and show who pays.",
                  "To keep a place in the group, the hero lets someone down. Show clearly what they did and who was hurt.",
                  long: "This story is long enough for a second mistake that is a result of the first."),
                p("The Turn", "Change what the hero believed about the group or a friend.",
                  "A reversal changes the picture: the popular person is not what they seem, the quiet friend has been paying attention, or the hero's own reputation is not what they thought. Its seeds were planted earlier. State plainly what has changed."),
                p("Standing Up", "Make the hero choose who they are in public.",
                  "The hero makes a clear choice in front of others, to own the mistake, stand with a friend or be themselves, and it costs them. Show how others respond."),
                p("Belonging", "Show where the hero ends up and who is with them.",
                  "Show the hero's place now, the friends who stayed and what the hero learned. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .youngAdultLineCrossed, category: .youngAdult, name: "A Line Crossed",
            summary: "The hero does something brave or wrong, faces the consequences, and grows up a little.",
            description: "The hero does something that crosses a line: a lie, a rule broken, a brave act for a good reason. The consequences arrive, the people who matter react, and the hero must decide whether to own it. The reader always knows what the hero did, why, and who is affected. The ending is an act of honesty or courage, and what follows.",
            bestFor: ["Coming-of-Age"],
            phases: [
                p("The Line", "Show what the hero wants enough to cross it.",
                  "Show the hero, what they want and the rule, promise or limit that stands in the way. Say plainly what they decide to do. State the central problem as one connected line, as in your instructions."),
                p("Crossing It", "Show the act and the first thrill of getting away with it.",
                  "The hero does it. Show clearly what happens and who helped or saw. Introduce the people who matter, each with who they are to the hero."),
                p("The Cost Arrives", "Let consequences begin and let the hero make it worse.",
                  "The consequences start. The hero covers, blames or hides, and someone is hurt. Keep a clear record of who knows what.",
                  long: "This story is long enough for a second cover-up that costs a friend."),
                p("The Turn", "Change what the hero believed about the consequences or who is on their side.",
                  "A reversal changes the picture: a trusted adult or friend already knew, the harm is bigger than they thought, or someone took the blame. Its seeds were planted earlier. State plainly what has changed."),
                p("Owning It", "Make the hero tell the truth or put it right.",
                  "The hero faces the people affected and says plainly what they did, and tries to put it right. Show how each person responds, and what it costs."),
                p("Growing Up a Little", "Show what has changed in the hero and their relationships.",
                  "Show what is repaired, what is not, and how the hero sees themselves now. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .youngAdultFirstLove, category: .youngAdult, name: "First Love",
            summary: "A first real crush or relationship, the thrill, the mistakes and what it teaches.",
            description: "The hero has a first real crush or relationship. The story shows the thrill, the awkwardness and the misunderstandings honestly, with feelings said plainly, and the hero learns something about themselves, not only about the other person. The reader always knows what each of them feels and what stands between them. The ending is warm, honest and age-appropriate.",
            bestFor: ["Teen Romance"],
            phases: [
                p("Noticing", "Show the hero first seeing the other person differently.",
                  "Introduce the hero and the other person, who they are and how they know each other. Show the moment the hero notices them. State the central question as one connected line."),
                p("Getting Closer", "Let them spend time together and show the awkward, real moments.",
                  "Show a few specific, ordinary scenes where they get to know each other, with one moment of real connection and one moment of embarrassment. Introduce the friend who has an opinion."),
                p("The Misstep", "Let the hero or the other person do something that hurts.",
                  "A misunderstanding, a friend's interference or a wrong word hurts one of them. Show clearly what each believes happened.",
                  long: "This story is long enough for a second misstep, bigger than the first."),
                p("The Turn", "Change what the hero believed about the other person or about themselves.",
                  "A reversal changes the picture: the other person felt something the hero did not see, or the hero's own fear was the real obstacle. Its seeds were planted earlier. State plainly what has changed."),
                p("Saying It", "Make the hero say what they feel.",
                  "The hero says plainly what they feel and what they are sorry for, and the other person answers honestly. Show what each risks."),
                p("What It Taught Them", "Show where they are and what the hero learned.",
                  "Show what happens between them and what the hero knows now about themselves. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .youngAdultSpeakingUp, category: .youngAdult, name: "Speaking Up",
            summary: "The hero sees something unfair, and instead of going along with the crowd, stands up for what they believe.",
            description: "The hero is part of a group that is going along with something unfair, such as leaving a classmate out, a rule that hurts someone or a joke that has gone too far. The hero feels it is wrong, says nothing at first, and then decides to stand up for what they believe even though it will cost them with people they care about. The reader always knows what is wrong, who is affected, what the hero believes and what speaking up could cost. The hero stands up peacefully, with words and honest actions, and the ending is hopeful: the stand makes a real difference, and the hero finds who stands with them.",
            bestFor: ["New Adult"],
            phases: [
                p("Going Along", "Show the hero in the crowd, going along with something that sits wrong.",
                  "Show the hero, the group they belong to and what the group is doing or accepting. Say plainly what the hero feels is wrong and why it matters to them. State the central problem as one connected line, as in your instructions."),
                p("Who Is Hurt", "Show clearly what is unfair and who it affects.",
                  "Introduce the person or cause that is affected, the leader of the crowd and one quiet person who also seems uneasy, each with who they are and what they want. Show one specific moment of the unfairness."),
                p("Staying Quiet", "Let the hero stay silent once and show what it costs.",
                  "The hero has a chance to speak and does not, because of what it would cost them socially. Show clearly what that silence leads to and how the hero feels about it.",
                  long: "This story is long enough for a second silence that costs a friendship or a chance to help."),
                p("The Turn", "Change what the hero believed about the crowd, a friend or the cost of speaking up.",
                  "A reversal changes the picture: others felt the same and were waiting for someone to go first, the leader has doubts of their own, or the person affected has been quietly brave all along. Its seeds were planted earlier. State plainly what has changed."),
                p("Speaking Up", "Make the hero stand up for what they believe, in front of others.",
                  "The hero says or does the right thing openly and calmly, and it costs them: a friend turns away, they are teased, or they lose their place in the group. Show clearly what they say, how people respond and who steps up beside them. No violence."),
                p("What Changed", "Show what the stand changed and who stands with the hero.",
                  "Show the difference the stand made for the person affected and for the group, who stayed and who came back, and who the hero is now. Tie it to the story's theme. Open nothing new, and leave nothing hanging.")
            ])
    ]

    // MARK: Children's

    static let childrensFlows: [GenreFlowDefinition] = [
        GenreFlowDefinition(
            kind: .childrensLittleQuest, category: .childrens, name: "The Little Quest",
            summary: "The hero sets out to fix one small, important problem, meets helpers, and finds a clever, kind solution.",
            description: "The hero has one small, clear problem, such as a lost thing, a broken thing or a missing friend. They set out to fix it, meet helpful and funny creatures, try three times, and find a clever, kind solution. Everything is told in simple words with a read-aloud rhythm, the problem is never frightening, and nobody is truly hurt. The ending is warm and satisfying.",
            notFor: ["Children's Mystery"],
            bestFor: ["Fairy Tale", "Middle Grade Adventure", "Children's Fantasy"],
            phases: [
                p("The Little Problem", "Show the hero and the one small problem they must fix.",
                  "Introduce the hero in a warm, simple way and say plainly what is wrong and why it matters to someone they love. State the problem as one clear line, as in your instructions."),
                p("Setting Out", "Send the hero on their way with a plan and a first helper.",
                  "The hero sets out, meets a first helper, and says what they hope. Use simple words and a playful sound or repeated phrase."),
                p("Try, Try Again", "Let the first try fail in a funny way, and the second try nearly work.",
                  "The hero tries once and it goes wrong in a silly way, and tries again with another helper. Keep it gentle, and let each helper bring something different.",
                  long: "This story is long enough for a third try, the funniest and nearest yet."),
                p("The Surprise", "Change what the hero understood about the problem.",
                  "A happy surprise changes the picture: the answer was closer than they thought, a helper had what was needed, or the problem was not what it seemed. Its seeds were planted earlier. State plainly what the hero now knows."),
                p("The Clever Idea", "Let the hero solve it with kindness and cleverness.",
                  "The hero uses what they have learned and the help of friends to fix the problem, in a clear way a child can follow."),
                p("Happily Home", "Finish warmly and say what the hero learned.",
                  "Show the hero home or happy, and what they learned in a simple, gentle line. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .childrensBigMixUp, category: .childrens, name: "The Big Mix-Up",
            summary: "A silly misunderstanding grows bigger and funnier until kindness sorts it out.",
            description: "A silly misunderstanding starts the story: a name mixed up, a message misheard, a surprise gone wrong. It grows bigger and funnier as more creatures join in, until everyone is in one muddle and kindness sorts it out. Words are simple, the funny parts are clear, and nobody is truly upset. The ending is warm.",
            bestFor: ["Children's Comedy", "Animal Fiction"],
            phases: [
                p("The Little Mix-Up", "Show the hero and the small misunderstanding that starts everything.",
                  "Introduce the hero warmly and show what was misheard or mixed up, and what the hero believes now. State the central problem as one clear line, as in your instructions."),
                p("Telling Everyone", "Let the hero tell a friend, who tells another, and the mix-up grows.",
                  "The mix-up passes from creature to creature and each adds a silly detail. Keep a clear sense of who thinks what."),
                p("The Muddle", "Bring everyone into one funny muddle.",
                  "All the creatures gather, each sure of a different thing. The hero tries to explain and makes it funnier.",
                  long: "This story is long enough for a second muddle, even sillier than the first."),
                p("The Clue", "Change what everyone understood with one small clue.",
                  "A happy surprise changes the picture: one creature remembers what was really said, or a small clue shows the truth. Its seeds were planted earlier. State plainly what the truth is."),
                p("Sorting It Out", "Let the hero set things right with kindness.",
                  "The hero says sorry and explains, and everyone laughs. A clear, gentle gesture mends any hurt feelings."),
                p("All Together", "Finish warmly with everyone friends again.",
                  "Show the group together and what the hero learned in a gentle line. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .childrensBraveHero, category: .childrens, name: "Brave Little Hero",
            summary: "The hero faces something that scares them, with a friend's help, and finds out they are braver than they thought.",
            description: "The hero is afraid of something small and real for a child, such as the dark, a new place, a big first day or speaking up. With the help of a friend and a clever idea, they face it a little at a time and find out they are braver than they thought. The fear is gentle and never truly dangerous, the words are simple, and the ending is warm.",
            bestFor: ["School Stories", "Coming-of-Age"],
            phases: [
                p("The Worry", "Show the hero and the one thing that scares them.",
                  "Introduce the hero warmly and say plainly what they are afraid of and what they would like to do if they were not. State the central problem as one clear line, as in your instructions."),
                p("A Friend Helps", "Give the hero a friend who understands.",
                  "Introduce a kind friend, with who they are and what they say or do that helps. Together they make a small plan."),
                p("A Tiny Step", "Let the hero take a first small step and feel the fear.",
                  "The hero does one small brave thing, and it is hard. Use sounds, pictures and simple repeating words to keep it playful.",
                  long: "This story is long enough for a second tiny step, a little braver than the first."),
                p("The Surprise", "Change what the hero thought about the scary thing.",
                  "A happy surprise changes the picture: the scary thing is smaller, kinder or funnier than they thought. Its seeds were planted earlier. State plainly what the hero now sees."),
                p("The Brave Moment", "Let the hero face it, in a way a child can follow.",
                  "The hero faces the thing, with a friend nearby, and does the brave thing in a clear and gentle way."),
                p("Proud and Cozy", "Finish warmly with the hero proud and safe.",
                  "Show the hero proud and cozy, and what they learned in a simple, gentle line. Open nothing new, and leave nothing hanging.")
            ]),
        GenreFlowDefinition(
            kind: .childrensGentleMystery, category: .childrens, name: "The Gentle Mystery",
            summary: "Something small goes missing or odd, and the hero finds a kind, surprising explanation.",
            description: "Something small is missing or odd, such as a lost toy, a mystery noise or a surprise note. The hero and a friend look for clues, follow a few funny wrong guesses and find a kind, surprising explanation. Nobody is wicked, nobody is truly hurt, and the person responsible is understood and forgiven. The words are simple and the ending is warm.",
            onlyFor: ["Children's Mystery"],
            bestFor: ["Children's Mystery"],
            phases: [
                p("The Little Mystery", "Show the hero and the small thing that is missing or odd.",
                  "Introduce the hero warmly and show what has gone missing or what is odd, and why it matters to someone. State the central problem as one clear line, as in your instructions."),
                p("Looking for Clues", "Let the hero and a friend find the first clues.",
                  "The hero and a friend find a clue, with a funny detail. Introduce one or two neighbors or creatures, each with who they are and one thing they were doing."),
                p("A Wrong Guess", "Let the first guess be funny and wrong.",
                  "The hero follows a clue to the wrong creature and makes a silly mistake. The creature is kind about it.",
                  long: "This story is long enough for a second wrong guess, even funnier than the first."),
                p("The Kind Surprise", "Change what the hero thought the answer was.",
                  "A happy surprise changes the picture: the answer is a kindness, a mix-up or a secret that is not wicked. Its seeds were planted earlier. State plainly what really happened."),
                p("Putting It Right", "Let the hero set it right with kindness.",
                  "The hero and the one responsible put it right together, and everyone is forgiven. Say plainly how."),
                p("Mystery Solved", "Finish warmly with everyone happy.",
                  "Show everyone together and what the hero learned in a gentle line. Open nothing new, and leave nothing hanging.")
            ])
    ]
}
