import Foundation

/// What kind of Mac a Mac is: a Mac mini, a MacBook Air, an iMac. The Mac says it of itself in kind 18
/// (`MacInfo.kind`), and a device keeps it with the saved Mac (`SavedMac.kind`) and draws that Mac's own shape
/// (MacIcon, on the device) wherever it draws the Mac.
///
/// The words are what goes on the wire: never renamed, never reused. A kind Apple makes later is a later word, which a
/// device that does not know it keeps and draws as no particular Mac, until a build that knows it. Nothing here guesses: a
/// Mac that cannot tell says nothing.
public enum MacKind {
    public static let macBookAir = "macbookair", macBookPro = "macbookpro", macBookNeo = "macbookneo", macBook = "macbook",
        macMini = "macmini", iMac = "imac", macStudio = "macstudio", macPro = "macpro"
    /// The same Macs before Apple changed their shape (Noah, 2026-12-27: "ensure that they are accurate as well"): a MacBook Air before
    /// 2022 and a MacBook Pro before 2021, and the 13-inch one of 2022, have no notch; a Mac mini before 2024 is the wide, flat one.
    public static let macBookAirNoNotch = "macbookairgen1", macBookProNoNotch = "macbookprogen1", macMiniWide = "macminigen2"

    /// Each kind with how Apple's own product names begin ("MacBook Pro (14-inch, 2023)"). The plain MacBook is last of
    /// the notebooks: every other notebook's name begins with its.
    static let families: [(kind: String, name: String)] = [
        (macBookAir, "MacBook Air"), (macBookPro, "MacBook Pro"), (macBookNeo, "MacBook Neo"), (macBook, "MacBook"),
        (macMini, "Mac mini"), (iMac, "iMac"), (macStudio, "Mac Studio"), (macPro, "Mac Pro"),
    ]

    /// macOS's type for a kind, in its table of Apple's devices: every model it knows conforms to its family's.
    public static func typeName(_ kind: String) -> String { "com.apple." + kind }

    /// The kind this Mac says of itself, from three sources, each asked only when the one before does not know:
    /// macOS's own table of models (`conforms`: whether this Mac's model is of the type with that name), the product's
    /// name as the Mac's firmware has it, and an Intel Mac's model identifier, whose letters are its kind ("Macmini8,1";
    /// Apple silicon's say only "Mac"). Nil when none says.
    public static func said(conforms: (String) -> Bool, productName: String?, model: String?) -> String? {
        family(conforms: conforms, productName: productName, model: model).map { earlier($0, model: model) ?? $0 }
    }

    /// Its earlier shape's word, for a model that has it. These are all there will ever be: every later one has the later shape.
    private static func earlier(_ kind: String, model: String?) -> String? {
        let model = model ?? "", letters = model.prefix { !("0"..."9").contains($0) }, major = Int(model.dropFirst(letters.count).prefix { ("0"..."9").contains($0) }) ?? 0
        switch kind {
        case macBookAir: return letters == "MacBookAir" ? macBookAirNoNotch : nil
        case macBookPro: return letters == "MacBookPro" && major < 18 || model == "Mac14,7" ? macBookProNoNotch : nil
        case macMini: return letters == "Macmini" || model == "Mac14,3" || model == "Mac14,12" ? macMiniWide : nil
        default: return nil
        }
    }

    private static func family(conforms: (String) -> Bool, productName: String?, model: String?) -> String? {
        if let family = families.first(where: { conforms(typeName($0.kind)) }) { return family.kind }
        if let productName, let family = families.first(where: { begins(productName, with: $0.name) }) { return family.kind }
        let letters = (model ?? "").prefix { !("0"..."9").contains($0) }.lowercased()
        if letters == "imacpro" { return iMac }
        return families.first { $0.kind == letters }?.kind
    }

    /// Whether a product's name is `name` or goes on after it with something other than a letter or a digit:
    /// "Mac Pro (2023)" is a Mac Pro, "Mac Professional" is not.
    private static func begins(_ product: String, with name: String) -> Bool {
        guard product.hasPrefix(name) else { return false }
        return product.dropFirst(name.count).first.map { !$0.isLetter && !$0.isNumber } ?? true
    }

    /// The longest word kept.
    static let longest = 24

    /// What a device keeps of a Mac's word: 1 to 24 small ASCII letters and digits, known to this build or not; anything
    /// else is no word at all.
    public static func clean(_ said: String?) -> String? {
        guard let said, (1...longest).contains(said.utf8.count),
              said.utf8.allSatisfy({ (0x61...0x7A).contains($0) || (0x30...0x39).contains($0) }) else { return nil }
        return said
    }
}
