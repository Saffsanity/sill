"""Mutants of what lies between a device's decoded picture and the app's sample (Sources/CameraFeed: CameraSamples,
CameraFit, CameraWords, CameraFeedEngine, Placeholder): each must compile and make camera-picture/main.swift fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
S = "Sources/CameraFeed/CameraSamples.swift"
F = "Sources/CameraFeed/CameraFit.swift"
P = "Sources/CameraFeed/CameraFitPolicy.swift"
E = "Sources/CameraFeed/CameraFeedEngine.swift"
D = "Sources/CameraFeed/Placeholder.swift"
M = [
    # The fault of 2026-12-22: Sill Camera described every picture of a size as it had described its first, its own words.
    ("the first description kept", S, "        if let kept = description, !CMVideoFormatDescriptionMatchesImageBuffer(kept, imageBuffer: image) { description = nil }\n", ""),
    ("a description made for every picture", S, "!CMVideoFormatDescriptionMatchesImageBuffer(kept, imageBuffer: image) { description = nil }", "true { _ = kept; description = nil }"),
    ("every sample a thirtieth of a second", S, "CMTime(value: 1, timescale: CMTimeScale(max(1, fps)))", "CMTime(value: 1, timescale: 30)"),
    ("every sample at the same moment", S, "presentationTimeStamp: time,", "presentationTimeStamp: .zero,"),
    ("the words' text without its last row", S, "        for row in 0..<size.height { luma += UnsafeRawBufferPointer", "        for row in 0..<1 { luma += UnsafeRawBufferPointer"),
    # The fit.
    ("an upright picture whole, black at its sides", F, "value: wanted == .fill ? kVTScalingMode_Trim : kVTScalingMode_Letterbox)", "value: kVTScalingMode_Letterbox)"),
    ("every picture cropped", F, "value: wanted == .fill ? kVTScalingMode_Trim : kVTScalingMode_Letterbox)", "value: kVTScalingMode_Trim)"),
    ("the first fit kept", F, "        if mode != wanted || transfer == nil {", "        if mode == nil {"),
    ("the switch turned while an app watches changes nothing", F, "            transfer = nil\n            let created = VTPixelTransferSessionCreate(allocator: kCFAllocatorDefault, pixelTransferSessionOut: &transfer)",
     "            let created = transfer != nil ? noErr : VTPixelTransferSessionCreate(allocator: kCFAllocatorDefault, pixelTransferSessionOut: &transfer)"),
    ("a picture stretched to the frame", F, "kVTScalingMode_Trim : kVTScalingMode_Letterbox", "kVTScalingMode_Normal : kVTScalingMode_Letterbox"),
    ("the first size kept", F, "        if pool.map({ $0.width != width || $0.height != height }) ?? true {", "        if pool == nil {"),
    ("memory only this process reads", F, "kCVPixelBufferHeightKey: height, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]", "kCVPixelBufferHeightKey: height]"),
    ("the switch without effect", P, "        fillsUpright && height > width && into.width > into.height ? .fill : .bars", "        height > width && into.width > into.height ? .fill : .bars"),
    # Sill Camera itself.
    ("pictures never sent on", E, "        case .send:\n            newest = image\n            picture(image, at: now)\n", "        case .send:\n            newest = image\n"),
    ("a picture shown once only", E, "            if let newest { picture(newest, at: now) }\n", "            break\n"),
    ("a stopped camera's picture kept", E, "            if policy.frameAt == nil { newest = nil }\n            publish()\n            tick(at: now)\n", "            publish()\n            tick(at: now)\n"),
    ("a picture kept when Sill leaves", E, "        body(&policy)\n        if policy.frameAt == nil { newest = nil }\n", "        body(&policy)\n"),
    ("the first words kept", E, "            if words?.said != said, let image", "            if words == nil, let image"),
    ("the words never drawn", E, "let image = Placeholder.draw(said) { words = (said, image) }", "let image = Placeholder.draw(said) { _ = image }"),
    ("Sill's words not shown until the next tick", E, "            publish()\n            tick(at: now)\n            return\n", "            publish()\n            return\n"),
    ("anyone's words taken", E, "let text = CameraWords.text(image), policy.said(text, by: client) else {", "let text = CameraWords.text(image), policy.said(text, by: policy.feeder ?? client) else {"),
    ("the demand said at every step", E, "        guard text != lastDemand else { return }\n", ""),
    ("the demand never said", E, "        demandChanged(text)\n", ""),
    ("the picture's showing not said", E, "            if policy.pictureSent() { publish() }\n", ""),
    ("the words' showing not said", E, "                if policy.wordsSent() { publish() }\n", ""),
    # The words as drawn.
    ("the words drawn as in a mirror", D, "        let height = CGFloat(h), width = CGFloat(w)\n", "        let height = CGFloat(h), width = CGFloat(w)\n        context.translateBy(x: width, y: 0); context.scaleBy(x: -1, y: 1)\n"),
    ("two sentences on one line", D, "p.line.split(separator: \"\\n\").enumerated()", "[p.line.replacingOccurrences(of: \"\\n\", with: \" \")].enumerated()"),
    ("the second sentence over the first", D, "centerY: height * (0.42 - 0.07 * CGFloat(i))", "centerY: height * 0.42"),
    ("words past the frame's sides", D, "        if bounds.width > width * 0.9, bounds.width > 0 {", "        if false {"),
    ("words in colour", D, "        memset(chroma, 0x80,", "        memset(chroma, 0x40,"),
]
sys.exit(0 if module.mutate("camera-picture", M, sys.argv[1]) else 1)
