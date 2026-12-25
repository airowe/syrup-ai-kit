import Foundation

/// What kind of error a call threw, for the outcome line of a debug build: `APIError rejected`,
/// `NSURLErrorDomain -1003`.
///
/// The line is stored and shown on screen, so a kind is made only of names the app was compiled with (a type,
/// an enum case, the error domain a type declares or the system defines) and the error's code. The error is
/// never asked to describe itself: a description is where a payload, a message or a failing URL comes out.
enum ErrorKind {
    static let characterLimit = 60

    static func text(of error: any Error) -> String {
        fitted(name(of: error))
    }

    /// The grammar's own limits on a kind: one line, none of the marks that end a call or a bracket, and no
    /// longer than `characterLimit`. The marks go scalar by scalar, as the reader finds them: ";" with an accent
    /// on it is one character, and not the character ";".
    static func fitted(_ kind: String) -> String {
        let marks = ";[]".unicodeScalars
        let kept = CallLine.singleLine(kind).unicodeScalars.filter { !marks.contains($0) }
        return String(String(String.UnicodeScalarView(kept)).prefix(characterLimit))
    }

    private static func name(of error: any Error) -> String {
        let type = typeName(of: error)
        let mirror = Mirror(reflecting: error)
        if mirror.displayStyle == .enum {
            return "\(type) \(caseName(of: error, reflectedAs: mirror) ?? String((error as NSError).code))"
        }
        guard hasItsOwnCode(error) else { return type }
        return "\(domainName(of: error) ?? type) \((error as NSError).code)"
    }

    /// A payload case is named by its mirror's only child, which names the case without printing the payload.
    /// A bare case prints as its own name, but only when the type has no say in how it's printed or reflected.
    private static func caseName(of error: any Error, reflectedAs mirror: Mirror) -> String? {
        let value: Any = error
        guard !(value is any CustomReflectable) else { return nil }
        if let label = mirror.children.first?.label { return isWord(label) ? label : nil }
        let printsItself = value is any CustomStringConvertible || value is any CustomDebugStringConvertible
            || value is any TextOutputStreamable
        guard !printsItself else { return nil }
        let name = String(describing: value)
        return isWord(name) ? name : nil
    }

    /// An `NSError`, or a Swift error that chose its own domain and code. Any other struct or class has the
    /// code 1, which says nothing.
    private static func hasItsOwnCode(_ error: any Error) -> Bool {
        let value: Any = error
        return type(of: value) is NSError.Type || value is any CustomNSError
    }

    /// The domain, when it can only be a name: one the system gives its own errors, or the one a Swift type
    /// declares for all of its errors. An `NSError` is made with any text for a domain (a host, a key, a
    /// sentence), and no shape tells that text from a name, so any other `NSError` is named by its type.
    ///
    /// A type that didn't choose a domain declares its full type name, and a declared domain with a space in it
    /// is a message; the type's name stands in for both.
    private static func domainName(of error: any Error) -> String? {
        let value: Any = error
        guard let declaring = value as? any CustomNSError else {
            let domain = (error as NSError).domain
            return systemDomains.contains(domain) ? domain : nil
        }
        let domain = type(of: declaring).errorDomain
        let isAName = !domain.isEmpty && domain.allSatisfy(CallLine.isNameCharacter)
        return isAName && domain != String(reflecting: type(of: error)) ? domain : nil
    }

    /// The domains of URL loading, Cocoa, POSIX, OSStatus, Mach and CFNetwork errors. CFNetwork's is spelled
    /// out because the watchOS SDK doesn't declare the constant, `kCFErrorDomainCFNetwork`.
    private static let systemDomains: Set<String> = [
        NSURLErrorDomain, NSCocoaErrorDomain, NSPOSIXErrorDomain, NSOSStatusErrorDomain, NSMachErrorDomain,
        "kCFErrorDomainCFNetwork",
    ]

    /// `Checkout.Failure`, without its module. A generic, private or local type is named without what it's
    /// nested in, because its full name holds its arguments' modules or a memory address.
    private static func typeName(of error: any Error) -> String {
        let type = type(of: error)
        let path = String(reflecting: type).split(separator: ".")
        guard path.count > 1, path.allSatisfy(isWord) else { return String(describing: type) }
        return path.dropFirst().joined(separator: ".")
    }

    private static func isWord(_ text: some StringProtocol) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }
}
