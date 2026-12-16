import Foundation
import MLXLMCommon

// MARK: - The hero's gender (Mode 2, all genres)
//
// The reader types the hero's name; the app never asks for a gender. A hero whose gender
// is not known is written with "they" ("Jimmy adjusted their boots"), which reads oddly for
// a name like Jimmy. This file finds the gender when it can be done with confidence:
//
//   1. a built-in list of common first names (two lists, ambiguous names left out);
//   2. for a name not in the list, a short question to the model, asked twice in different
//      words; the answer is used only when both answers are the same and are not "either";
//   3. otherwise nil, and the story keeps using "they".
//
// The result is stored with the story (`genders[hero]`) and the rest of the pipeline treats
// the hero like any other cast member of known gender. A later product decision may let the
// reader choose he / she / they next to the name field; that choice would simply replace
// this result.
//
// Nothing here is Mystery-specific.

enum TemplateNameGender {
    private static let logTag = "[FamilyRoadShow/TEMPLATES]"

    /// "woman" or "man" for a first name in the built-in list, else nil. Case-insensitive.
    static func known(_ firstName: String) -> String? {
        let key = firstName.trimmingCharacters(in: .whitespaces).lowercased()
        guard !key.isEmpty else { return nil }
        if womenNames.contains(key) { return "woman" }
        if menNames.contains(key) { return "man" }
        return nil
    }

    /// What was decided and how, for the test log.
    struct Result {
        var gender: String?
        var note: String
    }

    /// The hero's gender: stated in the hero box ("Maria, a woman who runs the inn"), else from the
    /// list, else (when allowed) from two questions to the model.
    static func infer(firstName: String, stated: String? = nil) async -> Result {
        if let stated {
            return Result(gender: stated, note: "\(firstName): \(stated) (stated in the hero description)")
        }
        if let found = known(firstName) {
            return Result(gender: found, note: "\(firstName): \(found) (built-in name list)")
        }
        guard AppConfig.localTemplateHeroGenderFromModel, AppConfig.localTemplateElaboration != .off else {
            return Result(gender: nil, note: "\(firstName): not in the name list, the model is not asked; the hero is written with \"they\"")
        }
        let first = await ask(firstName: firstName, question: "Is the first name \"\(firstName)\" usually given to a boy or man, to a girl or woman, or to either? Answer with one word: man, woman or either.")
        let second = await ask(firstName: firstName, question: "Which is more likely for a person called \"\(firstName)\": a man or a woman? Answer with one word: man, woman or either.")
        if let a = first.answer, let b = second.answer, a == b, a != "either" {
            return Result(gender: a, note: "\(firstName): \(a) (model, both answers agree: \"\(first.raw)\" / \"\(second.raw)\")")
        }
        return Result(gender: nil, note: "\(firstName): unsure (model said \"\(first.raw)\" / \"\(second.raw)\"); the hero is written with \"they\"")
    }

    /// One question; the answer is "man", "woman", "either" or nil (not understood).
    private static func ask(firstName: String, question: String) async -> (answer: String?, raw: String) {
        let system = "You answer with exactly one word."
        let prefill = "Answer:"
        let started = Date()
        var parameters = GenerateParameters(maxTokens: 6, temperature: 0.1)
        parameters.topP = AppConfig.localStoryTopP
        parameters.topK = AppConfig.localStoryTopK
        do {
            let reply = try await MLXModelProvider.shared.respond(
                continuing: prefill, to: question, instructions: system,
                generateParameters: parameters, minNewTokens: 1, stopAfterSentences: nil
            )
            let word = reply.lowercased()
                .split(whereSeparator: { !$0.isLetter })
                .first.map(String.init) ?? ""
            let result: (answer: String?, raw: String)
            switch word {
            case "man", "boy", "male", "men": result = ("man", word)
            case "woman", "girl", "female", "women": result = ("woman", word)
            case "either", "both", "neutral", "unisex": result = ("either", word)
            default: result = (nil, word.isEmpty ? "(nothing)" : word)
            }
            TemplateMarkupLog.shared.addResult(tag: "NAME GENDER", seconds: Date().timeIntervalSince(started), accepted: result.answer != nil,
                                               detail: "\"\(firstName)\" answered \"\(result.raw)\"" + (result.answer == nil ? " (not understood)" : ""))
            return result
        } catch {
            TemplateMarkupLog.shared.addResult(tag: "NAME GENDER", seconds: Date().timeIntervalSince(started), accepted: false, detail: "the model call failed")
            return (nil, "(error)")
        }
    }

    // MARK: Built-in names (lower case). Names that are common for both are left out on purpose.

    static let womenNames: Set<String> = Set("""
    abby abigail ada adele adriana agnes aileen alice alicia alison alma amanda amber amelia amy ana angela angelica anita ann anna anne annie april ariana arlene audrey aurora ava barbara beatrice becky bella bernice beth bethany betty beverly bianca blanche bonnie brenda bridget brittany camila camille candace carla carmen carol caroline carolyn cassandra catherine cecilia celia charlotte chloe christina christine cindy claire clara clarissa claudia colleen connie cora cynthia daisy daphne darlene dawn deborah delia denise diana diane dolores donna dora doris dorothy edith edna eileen elaine eleanor elena eliza elizabeth ella ellen elsa elsie emily emma erica erin esme estelle esther ethel eva evelyn faith fiona florence frances gabriella gail gemma georgia gertrude gina gladys gloria grace gwen hannah harriet hazel heather heidi helen helena henrietta hilda holly ida imogen irene iris isabel isabella ivy jackie jane janet janice jasmine jennifer jenny jessica jill joan joanna josephine joy joyce judith judy julia juliana julie june karen kate katherine kathleen kathryn katie kayla kim kimberly laura lauren leah lena leona lila lillian lily linda lisa lois lola loretta lori lorraine louisa louise lucia lucille lucy lydia mabel madeline madison maggie maisie mandy margaret margo maria marian marie marilyn marjorie martha mary matilda maureen maxine may megan melanie melissa mia michelle mildred millie mimi miranda miriam molly monica nadia nancy naomi natalie natasha nellie nina nora norma olive olivia opal paige pamela patricia paula pauline pearl penelope peggy phoebe phyllis polly priscilla rachel rebecca regina renee rhoda rita roberta robyn rosa rosalie rose rosemary rosie ruby ruth sabrina sally samantha sandra sara sarah selma sharon sheila shirley sofia sophia sophie stella stephanie sue susan susie sylvia tabitha tamara tammy teresa tessa thelma tiffany tina valentina valerie vanessa vera veronica victoria viola violet virginia vivian wanda wendy whitney willa wilma winifred winnie yvonne zelda zoe zora beatrix
    aisha anjali aoife astrid bree carly cheryl clare clarice constance corinne debra dina eloise eve fatima fern freya gillian greta hana hope ines ingrid jacqueline jeanette jodie kara kendra kirsten lakshmi layla leila lia lotte maeve maia maya meera mei mira nell niamh odette orla petra pilar priya rhea sakura saoirse sinead siobhan sunita susanna suzanne tanya tess theresa willow yasmin yolanda yuki
    """.split(whereSeparator: { $0.isWhitespace }).map(String.init))

    static let menNames: Set<String> = Set("""
    aaron abe abraham adam adrian aiden albert alden alec alexander alfred alvin andre andrew andy angelo anthony archie arnold arthur austin barry bart ben benjamin benny bernard bert bill billy blake bob bobby boris brad bradley brandon brendan brent brett brian bruce bryan caleb calvin carl carlos cecil cedric charles chester christian christopher clarence clark claude clay clayton clifford clint clyde cody colin connor conrad cory craig curtis cyrus dallas damon dan daniel danny darren dave david dean dennis derek desmond dexter diego dominic don donald donny doug douglas duke duncan dustin dwight dylan earl ed eddie edgar edmund edward edwin elijah elliot elmer emil emmett eric ernest ethan eugene evan everett ezra felix ferdinand finn floyd francis frank franklin fred freddie frederick gabriel gareth gary gavin gene geoffrey george gerald gideon gilbert glen glenn gordon graham grant greg gregory gus guy hal hank harold harrison harry harvey hector henry herbert herman howard hubert hugh hugo ian ignacio isaac isaiah ivan jack jacob jake james jared jason jasper jay jeff jeffrey jeremy jerome jerry jim jimmy joe joel joey john johnny jonah jonathan joseph josh joshua juan julian julius justin keith kenneth kevin kirk kyle lance larry lawrence leo leon leonard leroy lester lewis liam lloyd logan louie louis lucas luke luis malcolm manuel marcus mario mark marshall martin marvin mason matt matthew maurice max melvin michael micah mickey miguel mike miles milton mitchell morris moses murray nathan nathaniel ned neil nelson nicholas nick nico noah noel norman oliver oscar otis owen pablo patrick paul pedro percy perry pete peter phil philip phillip preston quentin rafael ralph randall randy ray raymond reggie rex richard rick ricky robert rodney roger roland ron ronald ronnie ross roy rudy russell ryan samuel santiago scott sean sebastian seth shane shawn sidney simon stanley stephen steve steven stuart ted teddy terrence theodore thomas tim timothy toby todd tom tommy tony travis trevor tristan troy tyler victor vincent vernon wade wallace walter warren wayne wesley wilbur wilfred will willard william willie wilson winston wyatt xavier zachary zack dalton nico
    ahmed ali anders arjun clement erik garrett hassan javier jesse jorge jose ken khalid kurt lars magnus marc mateo nils olaf omar ramon ravi reginald ricardo sergio soren sven tariq
    """.split(whereSeparator: { $0.isWhitespace }).map(String.init))
}
