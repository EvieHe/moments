import Foundation

enum SupplementalDecorSearch {
    static func tags(_ asset:VectorKitCatalog.Asset)->String {
        let categories=["ins":"生活 物件 写实 摄影 ins 韩系","jelly":"果冻 玻璃 水晶 金属 韩系","ink":"手绘 简笔画 线稿 美式 黑白","paper":"纸片 撕纸 便签 信纸","tape":"胶带 和纸 贴纸","watercolor":"水彩 复古 插画","lettering":"艺术字 英文 字体 文字","color-doodle":"彩色 手绘 插画"]
        let terms:[String:String]=["headphones":"耳机","earbuds":"耳机","ballet":"芭蕾鞋 鞋","cake":"蛋糕 甜点","cherr":"樱桃","phone":"手机","heart":"爱心 心形","hair clip":"发夹","americano":"咖啡 冰美式","matcha":"抹茶","bow":"蝴蝶结 丝带","lily":"百合 花","flower":"花 花朵","ring":"戒指","star":"星星","cat":"猫","bear":"小熊","butterfly":"蝴蝶","clover":"四叶草","ribbon":"丝带","ice":"冰块","cloud":"云朵","book":"书 阅读","door":"门","window":"窗","boat":"船","mountain":"山","swing":"秋千","umbrella":"雨伞","bicycle":"自行车","vase":"花瓶","grid":"格子","receipt":"小票","paper":"纸","tulip":"郁金香","planet":"星球","shell":"贝壳","sunglasses":"墨镜 眼镜","polaroid":"拍立得","silver":"银色","pink":"粉色","blue":"蓝色","green":"绿色"]
        let name=asset.name.lowercased()
        return ([categories[asset.category] ?? ""]+terms.keys.sorted().filter{name.contains($0)}.compactMap{terms[$0]}).joined(separator:" ")
    }
}
