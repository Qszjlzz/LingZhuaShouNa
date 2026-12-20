import Foundation

struct PublicNote {
    var title:String
    var author:String
    var body:String
    var urls:[URL]
    var completeList:Bool
    static func accepts(_ url:URL) -> Bool {
        guard let host=url.host?.lowercased(),url.scheme=="https" else {return false}
        return ["xiaohongshu.com","xhslink.com"].contains { host==$0 || host.hasSuffix("."+$0) }
    }
    static func parse(_ page:String,id:String) -> PublicNote? {
        guard !id.isEmpty,!page.contains("你访问的页面不见了") else {return nil}
        func clean(_ text:String) -> String {
            text.replacingOccurrences(of:"&amp;",with:"&").replacingOccurrences(of:"&quot;",with:"\"").replacingOccurrences(of:"&#39;",with:"'").replacingOccurrences(of:"&lt;",with:"<").replacingOccurrences(of:"&gt;",with:">")
        }
        func media(_ raw:String) -> URL? {
            guard var parts=URLComponents(string:clean(raw)),let h=parts.host?.lowercased(),h.hasSuffix(".xhscdn.com"), !parts.path.contains("logo"), !parts.path.contains("avatar") else { return nil }
            parts.scheme="https"
            return parts.url
        }
        // Only use the requested note's public payload. Never run page scripts.
        if let start=page.range(of:"window.__INITIAL_STATE__="),
           let end=page.range(of:"</script>",range:start.upperBound..<page.endIndex) {
            let raw=String(page[start.upperBound..<end.lowerBound]).trimmingCharacters(in:CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn:";"))).replacingOccurrences(of:":undefined,",with:":null,").replacingOccurrences(of:":undefined}",with:":null}")
            if let obj=try? JSONSerialization.jsonObject(with:Data(raw.utf8)) as? [String:Any],
               let state=obj["note"] as? [String:Any],let map=state["noteDetailMap"] as? [String:Any],
               let item=map[id] as? [String:Any],let note=item["note"] as? [String:Any],note["noteId"] as? String == id,
               let desc=note["desc"] as? String,let list=note["imageList"] as? [[String:Any]], !list.isEmpty {
                let links=list.compactMap { media($0["urlDefault"] as? String ?? $0["url"] as? String ?? "") }
                return PublicNote(title:note["title"] as? String ?? "",author:(note["user"] as? [String:Any])?["nickname"] as? String ?? "",body:desc,urls:links,completeList:links.count==list.count && note["type"] as? String != "video")
            }
        }
        guard page.contains(id),let regex=try? NSRegularExpression(pattern:#"<meta\s+[^>]*>"#,options:.caseInsensitive) else { return nil }
        var fields=[String:[String]]()
        for match in regex.matches(in:page,range:NSRange(page.startIndex...,in:page)) {
            guard let range=Range(match.range,in:page) else {continue}
            let tag=String(page[range])
            func attr(_ key:String)->String? {
                guard let r=try? NSRegularExpression(pattern:key + #"\s*=\s*(["'])(.*?)\1"#,options:.caseInsensitive),let m=r.firstMatch(in:tag,range:NSRange(tag.startIndex...,in:tag)),let v=Range(m.range(at:2),in:tag) else {return nil}
                return clean(String(tag[v]))
            }
            if let key=attr("property") ?? attr("name"),let text=attr("content") { fields[key,default:[]].append(text) }
        }
        guard let title=fields["og:title"]?.first,!title.isEmpty,!title.contains("安全验证"),!title.contains("你的生活兴趣社区") else {return nil}
        return PublicNote(title:title,author:"",body:fields["og:description"]?.first ?? "",urls:(fields["og:image"] ?? []).compactMap(media),completeList:false)
    }

    static func fetch(_ url:URL) async throws -> (PublicNote,[Data],URL) {
        guard accepts(url) else { throw URLError(.badURL) }
        let cfg=URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest=10
        cfg.httpShouldSetCookies=false
        let session=URLSession(configuration:cfg)
        defer {session.invalidateAndCancel()}
        let (raw,response)=try await session.data(from:url)
        guard let final=response.url,accepts(final),raw.count<8_000_000,let page=String(data:raw,encoding:.utf8),
              let parsed=parse(page,id:final.lastPathComponent) else { throw URLError(.cannotParseResponse) }
        var images=[Data]()
        for source in parsed.urls.prefix(20) {
            try Task.checkCancellation()
            guard let (data,r)=try? await session.data(from:source),r.mimeType?.hasPrefix("image/")==true,
                  data.count<15_000_000,let jpg=LibraryImageData.downsample(data) else {continue}
            if !images.contains(jpg) { images.append(jpg) }
        }
        return (parsed,images,final)
    }
}
