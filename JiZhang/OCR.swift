import Foundation
import UIKit
import Vision

struct RecognizedEntry {
    var amountCents: Int?
    var categoryName: String?
    var note: String?
    var date: Date?
    var amountUncertain: Bool = false
    var categoryUncertain: Bool = false
}

enum OCR {
    static func recognize(image: UIImage) async -> RecognizedEntry {
        guard let cg = image.cgImage else { return RecognizedEntry() }
        let lines: [String] = await withCheckedContinuation { cont in
            var resumed = false
            let lock = NSLock()
            func resumeOnce(_ value: [String]) {
                lock.lock()
                defer { lock.unlock() }
                if !resumed {
                    resumed = true
                    cont.resume(returning: value)
                }
            }
            let request = VNRecognizeTextRequest { req, _ in
                let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
                let texts = obs.compactMap { $0.topCandidates(1).first?.string }
                resumeOnce(texts)
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            request.usesLanguageCorrection = false
            let handler = VNImageRequestHandler(cgImage: cg, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    resumeOnce([])
                }
            }
        }
        return parse(lines: lines)
    }

    static func parse(lines: [String]) -> RecognizedEntry {
        var result = RecognizedEntry()
        let joined = lines.joined(separator: "\n")

        // 金额：优先 ¥/￥ 后或「元」前的数字，其次含支付/金额/合计/实付行的数字，最后最大候选
        var marked: [Int] = []
        var keywordLine: [Int] = []
        var all: [Int] = []

        for line in lines {
            let nums = numbers(in: line)
            all.append(contentsOf: nums)
            if line.contains("¥") || line.contains("￥") || line.contains("元") {
                marked.append(contentsOf: nums)
            }
            if line.contains("支付") || line.contains("金额") || line.contains("合计") || line.contains("实付") || line.contains("付款") {
                keywordLine.append(contentsOf: nums)
            }
        }
        if let v = marked.max() {
            result.amountCents = v
        } else if let v = keywordLine.max() {
            result.amountCents = v
            result.amountUncertain = true
        } else if let v = all.filter({ $0 >= 100 }).max() {
            result.amountCents = v
            result.amountUncertain = true
        }

        // 商家名：第一行不含金额/日期/支付状态的短文本
        let skipWords = ["支付成功", "付款成功", "交易成功", "微信支付", "支付宝", "账单", "详情", "完成", "返回"]
        for line in lines {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.count < 2 || t.count > 24 { continue }
            if skipWords.contains(where: { t.contains($0) }) { continue }
            if t.contains("¥") || t.contains("￥") { continue }
            if t.range(of: #"^\d+(\.\d+)?$"#, options: .regularExpression) != nil { continue }
            if t.range(of: #"\d{4}[-/年]\d{1,2}"#, options: .regularExpression) != nil { continue }
            result.note = t
            break
        }

        // 分类猜测
        let rules: [(String, [String])] = [
            ("餐饮", ["面", "饭", "餐", "咖啡", "奶茶", "外卖", "美团", "饿了么", "食堂", "小吃", "火锅", "烧烤", "茶", "烘焙", "面包"]),
            ("交通", ["地铁", "公交", "打车", "滴滴", "加油", "停车", "高铁", "机票", "出行"]),
            ("购物", ["超市", "淘宝", "京东", "拼多多", "商场", "便利店", "天猫", "唯品会"]),
            ("居住", ["房租", "水电", "物业", "燃气", "宽带", "话费"]),
            ("娱乐", ["电影", "游戏", "KTV", "会员", "视频", "音乐"]),
            ("医疗", ["药", "医院", "诊所", "体检"]),
            ("教育", ["书", "课程", "培训", "学费"]),
            ("基金定投", ["基金", "定投", "理财"])
        ]
        var guessed: String? = nil
        for (cat, words) in rules {
            if words.contains(where: { joined.contains($0) }) {
                guessed = cat
                break
            }
        }
        if let g = guessed {
            result.categoryName = g
        } else {
            result.categoryName = "其他"
            result.categoryUncertain = true
        }

        // 日期时间
        result.date = parseDate(from: joined)
        return result
    }

    /// 提取一行中的金额候选（分）
    static func numbers(in line: String) -> [Int] {
        var out: [Int] = []
        let pattern = #"\d{1,3}(?:,\d{3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return out }
        let ns = line as NSString
        for m in regex.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
            let s = ns.substring(with: m.range).replacingOccurrences(of: ",", with: "")
            // 排除年份/日期碎片：纯 4 位整数且在 2020-2035 视为年份
            if !s.contains("."), let iv = Int(s), iv >= 2020, iv <= 2035 { continue }
            if let v = Double(s), v > 0, v <= 1_000_000 {
                out.append(Int((v * 100).rounded()))
            }
        }
        return out
    }

    static func parseDate(from text: String) -> Date? {
        let cal = Calendar.current
        // yyyy-MM-dd HH:mm / yyyy/MM/dd HH:mm / yyyy年M月d日 HH:mm
        let patterns = [
            #"(\d{4})[-/年](\d{1,2})[-/月](\d{1,2})日?\s+(\d{1,2}):(\d{2})"#,
            #"(\d{4})[-/年](\d{1,2})[-/月](\d{1,2})"#,
            #"(\d{1,2})月(\d{1,2})日\s+(\d{1,2}):(\d{2})"#
        ]
        for (idx, pattern) in patterns.enumerated() {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let ns = text as NSString
            guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { continue }
            func group(_ i: Int) -> Int? {
                guard i < m.numberOfRanges, m.range(at: i).location != NSNotFound else { return nil }
                return Int(ns.substring(with: m.range(at: i)))
            }
            var comps = DateComponents()
            if idx == 0 {
                comps.year = group(1); comps.month = group(2); comps.day = group(3)
                comps.hour = group(4); comps.minute = group(5)
            } else if idx == 1 {
                comps.year = group(1); comps.month = group(2); comps.day = group(3)
                comps.hour = cal.component(.hour, from: Date())
                comps.minute = cal.component(.minute, from: Date())
            } else {
                comps.year = cal.component(.year, from: Date())
                comps.month = group(1); comps.day = group(2)
                comps.hour = group(3); comps.minute = group(4)
            }
            if let d = cal.date(from: comps) { return d }
        }
        return nil
    }
}
