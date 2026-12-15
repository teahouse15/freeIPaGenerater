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
    struct Line {
        let text: String
        let height: CGFloat
        let top: CGFloat
    }

    static func recognize(image: UIImage) async -> RecognizedEntry {
        guard let cg = image.cgImage else { return RecognizedEntry() }
        let lines: [Line] = await withCheckedContinuation { cont in
            var resumed = false
            let lock = NSLock()
            func resumeOnce(_ value: [Line]) {
                lock.lock()
                defer { lock.unlock() }
                if !resumed {
                    resumed = true
                    cont.resume(returning: value)
                }
            }
            let request = VNRecognizeTextRequest { req, _ in
                let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
                let found: [Line] = obs.compactMap { o in
                    guard let s = o.topCandidates(1).first?.string else { return nil }
                    return Line(text: s, height: o.boundingBox.height, top: o.boundingBox.origin.y + o.boundingBox.height)
                }
                // Vision 坐标原点在左下，按 top 降序即从上到下
                resumeOnce(found.sorted { $0.top > $1.top })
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

    struct Candidate {
        let cents: Int
        let hasDecimal: Bool
        let height: CGFloat
        let marked: Bool
        let standalone: Bool
        let keyword: Bool
        let actualPay: Bool
        let discountLine: Bool
    }

    static func parse(lines ocrLines: [Line]) -> RecognizedEntry {
        var result = RecognizedEntry()
        let lines = ocrLines.map { $0.text }
        let joined = lines.joined(separator: "\n")

        // 金额提取优先级：¥/￥ 标记 > 独立成行的大字金额（字号最高）> 实付/金额标签行 > 独立整数 > 任意两位小数
        // 不再用「最大候选」兜底，避免抓到 600ml 这类规格数字
        let allCandidates = ocrLines.flatMap { candidates(in: $0) }
        func pick(_ pool: [Candidate]) -> Candidate? {
            pool.sorted {
                if $0.height != $1.height { return $0.height > $1.height }
                return $0.hasDecimal && !$1.hasDecimal
            }.first
        }
        let normal = allCandidates.filter { !$0.discountLine }
        if let v = pick(normal.filter { $0.marked }) ?? pick(allCandidates.filter { $0.marked }) {
            result.amountCents = v.cents
        } else if let v = pick(normal.filter { $0.standalone && $0.hasDecimal }) {
            result.amountCents = v.cents
        } else if let v = pick(normal.filter { $0.actualPay }) ?? pick(normal.filter { $0.keyword }) {
            result.amountCents = v.cents
            result.amountUncertain = true
        } else if let v = pick(normal.filter { $0.standalone }) {
            result.amountCents = v.cents
            result.amountUncertain = true
        } else if let v = pick(normal.filter { $0.hasDecimal }) {
            result.amountCents = v.cents
            result.amountUncertain = true
        }

        // 商家名：第一行不含金额/日期/支付状态的短文本
        let skipWords = ["支付成功", "付款成功", "交易成功", "微信支付", "支付宝", "账单", "详情", "完成", "返回"]
        for line in lines {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.count < 2 || t.count > 24 { continue }
            if skipWords.contains(where: { t.contains($0) }) { continue }
            if t.contains("¥") || t.contains("￥") { continue }
            if t.range(of: #"^-?\d+(\.\d+)?$"#, options: .regularExpression) != nil { continue }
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

    /// 提取一行中的金额候选，带上下文标记并排除规格/日期/卡号等非金额数字
    static func candidates(in line: Line) -> [Candidate] {
        let text = line.text
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)

        // 排除区间：日期、时间、银行卡尾号（括号内4位）、长订单号
        var excluded: [NSRange] = []
        let excludePatterns = [
            #"\d{4}[-/年]\d{1,2}[-/月]\d{1,2}日?"#,
            #"\d{1,2}月\d{1,2}日"#,
            #"\d{1,2}:\d{2}(:\d{2})?"#,
            #"[（(]\d{4}[）)]"#,
            #"\d{9,}"#
        ]
        for pat in excludePatterns {
            if let re = try? NSRegularExpression(pattern: pat) {
                excluded.append(contentsOf: re.matches(in: text, range: full).map { $0.range })
            }
        }

        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let standalone = trimmed.range(of: #"^-?\s?[¥￥]?\s?\d{1,3}(,\d{3})*(\.\d{1,2})?$"#, options: .regularExpression) != nil
        let discountLine = ["立减", "优惠", "折扣", "红包", "返现", "积分"].contains { text.contains($0) }
        let actualPay = text.contains("实付") || text.contains("实际支付")
        let keyword = actualPay || ["支付金额", "付款金额", "订单金额", "应付", "合计", "总计", "金额"].contains { text.contains($0) }

        var out: [Candidate] = []
        let pattern = #"-?\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|-?\d+(?:\.\d{1,2})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return out }
        for m in regex.matches(in: text, range: full) {
            let r = m.range
            if excluded.contains(where: { NSIntersectionRange($0, r).length > 0 }) { continue }
            // 紧贴其他数字说明是更长数字串的一部分（如订单号碎片）
            if r.location > 0 {
                let prev = ns.substring(with: NSRange(location: r.location - 1, length: 1))
                if prev.rangeOfCharacter(from: .decimalDigits) != nil { continue }
            }
            let end = r.location + r.length
            if end < ns.length {
                let next = ns.substring(with: NSRange(location: end, length: 1))
                if next.rangeOfCharacter(from: .decimalDigits) != nil { continue }
                // 单位后缀：600ml / 500g / 2kg / 1L / 4积分 / 95% 不是金额
                let suffix = ns.substring(from: end)
                if suffix.range(of: #"^\s*(ml|mL|ML|kg|KG|积分|%|g(?![a-zA-Z])|L(?![a-zA-Z]))"#, options: .regularExpression) != nil { continue }
            }
            let raw = ns.substring(with: r).replacingOccurrences(of: ",", with: "")
            let hasDecimal = raw.contains(".")
            let digits = raw.filter { $0.isNumber }
            if !hasDecimal {
                // 纯整数：年份、尾号等直接排除；过长整数不是金额
                if digits.count >= 5 { continue }
                if let iv = Int(digits), iv >= 2020, iv <= 2035, digits.count == 4 { continue }
            }
            guard let v = Double(raw), abs(v) > 0, abs(v) <= 1_000_000 else { continue }
            // ¥/￥ 标记：数字前（允许隔着 - 或空格）出现货币符号
            var marked = false
            if r.location > 0 {
                let prefix = ns.substring(to: r.location)
                if let last = prefix.last(where: { !$0.isWhitespace && $0 != "-" }), last == "¥" || last == "￥" {
                    marked = true
                }
            }
            out.append(Candidate(cents: Int((abs(v) * 100).rounded()),
                                 hasDecimal: hasDecimal,
                                 height: line.height,
                                 marked: marked,
                                 standalone: standalone,
                                 keyword: keyword,
                                 actualPay: actualPay,
                                 discountLine: discountLine))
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
