import AppKit
import Carbon

/// The Cocoa value of an Apple Event descriptor. A command parameter of type
/// `any` (the Standard Suite's `set … to`) reaches `evaluatedArguments`
/// undecoded, so code that checks the value's type has to decode it first:
/// text becomes a `String`, a boolean a `Bool`, an integer an `Int`, a real a
/// `Double`, a date a `Date`, `missing value` `nil`, a list an `[Any]`, a
/// record a `[String: Any]` keyed by its four-character codes, and an object
/// specifier an `NSScriptObjectSpecifier`. Anything else stays a descriptor.
public enum ScriptDescriptorValue {

    public static func decode(_ value: Any?) -> Any? {
        guard let descriptor = value as? NSAppleEventDescriptor else { return value }
        return decode(descriptor)
    }

    public static func decode(_ descriptor: NSAppleEventDescriptor) -> Any? {
        switch descriptor.descriptorType {
        case DescType(typeNull), DescType(cMissingValue):
            return nil
        case DescType(typeType) where descriptor.typeCodeValue == DescType(cMissingValue):
            return nil
        case DescType(typeUnicodeText), DescType(typeUTF8Text), DescType(typeChar),
             DescType(typeStyledText), DescType(typeIntlText):
            return descriptor.stringValue
        case DescType(typeBoolean), DescType(typeTrue), DescType(typeFalse):
            return descriptor.booleanValue
        case DescType(typeSInt16), DescType(typeSInt32), DescType(typeUInt16):
            return Int(descriptor.int32Value)
        case DescType(typeSInt64), DescType(typeUInt32), DescType(typeUInt64):
            let number = descriptor.doubleValue
            return Int(exactly: number) ?? number
        case DescType(typeIEEE32BitFloatingPoint), DescType(typeIEEE64BitFloatingPoint):
            return descriptor.doubleValue
        case DescType(typeLongDateTime):
            return descriptor.dateValue
        case DescType(typeAEList):
            guard descriptor.numberOfItems > 0 else { return [Any]() }
            return (1...descriptor.numberOfItems).map { index -> Any in
                descriptor.atIndex(index).flatMap(decode) ?? NSNull()
            }
        case DescType(typeAERecord):
            var record: [String: Any] = [:]
            guard descriptor.numberOfItems > 0 else { return record }
            for index in 1...descriptor.numberOfItems {
                let keyword = descriptor.keywordForDescriptor(at: index)
                record[fourCharacters(keyword)] = descriptor.atIndex(index).flatMap(decode) ?? NSNull()
            }
            return record
        case DescType(typeObjectSpecifier):
            return NSScriptObjectSpecifier(descriptor: descriptor) ?? descriptor
        default:
            return descriptor.stringValue ?? descriptor
        }
    }

    private static func fourCharacters(_ code: AEKeyword) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8((code >> $0) & 0xFF) }
        return String(bytes: bytes, encoding: .macOSRoman) ?? String(code)
    }
}
