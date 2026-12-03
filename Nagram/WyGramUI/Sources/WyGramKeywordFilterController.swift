import AccountContext
import Display
import NagramSettings
import TelegramPresentationData
import UIKit

// MARK: NAGRAM — retain the old WyGram substring filter and its saved keyword list.
public func wygramKeywordFilterController(context: AccountContext) -> ViewController {
    let data = context.sharedContext.currentPresentationData.with { $0 }
    let chinese = data.strings.baseLanguageCode.hasPrefix("zh")
    let wrapper = WyGramSettingsWrapper(theme: data.theme, strings: data.strings)
    wrapper.title = chinese ? "关键词过滤" : "Keyword Filter"
    wrapper.bind(controller: WyGramKeywordFilterTable(theme: data.theme, chinese: chinese))
    return wrapper
}

private final class WyGramKeywordFilterTable: WyGramSettingsTableController {
    private let chinese: Bool
    private var keywords: [String] { NagramSettings.shared.wygramKeywordFilters }

    init(theme: PresentationTheme, chinese: Bool) {
        self.chinese = chinese
        super.init(theme: theme)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func numberOfSections(in tableView: UITableView) -> Int { 2 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return section == 0 ? 1 : self.keywords.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return section == 1 ? (self.chinese ? "已保存的关键词" : "Saved Keywords") : nil
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        return section == 0 ? (self.chinese ? "包含关键词的接收消息会降低显示亮度，仍可阅读。按原文匹配，区分大小写；不删除消息，也不会自动上报已读。原 WyGram 的关键词会继续保留。" : "Incoming messages containing a keyword are dimmed and remain readable. Matching is case-sensitive. Messages are not deleted or automatically marked read. Existing WyGram keywords are retained.") : nil
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        self.style(cell)
        if indexPath.section == 0 {
            cell.textLabel?.text = self.chinese ? "添加关键词" : "Add Keyword"
            cell.textLabel?.textColor = self.settingsTheme.list.itemAccentColor
            cell.imageView?.image = UIImage(systemName: "plus.circle")
        } else {
            cell.textLabel?.text = self.keywords[indexPath.row]
            cell.selectionStyle = .none
        }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.section == 0 else { return }
        let alert = UIAlertController(title: self.chinese ? "添加关键词" : "Add Keyword", message: nil, preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = self.chinese ? "关键词" : "Keyword"
            field.autocorrectionType = .no
            field.autocapitalizationType = .none
        }
        alert.addAction(UIAlertAction(title: self.chinese ? "取消" : "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: self.chinese ? "添加" : "Add", style: .default, handler: { [weak self, weak alert] _ in
            guard let self, let value = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return }
            var keywords = self.keywords
            guard !keywords.contains(value) else { return }
            keywords.append(value)
            NagramSettings.shared.wygramKeywordFilters = keywords
            self.tableView.reloadData()
        }))
        self.present(alert, animated: true)
    }

    override func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        return indexPath.section == 1
    }

    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.section == 1 else { return }
        var keywords = self.keywords
        guard keywords.indices.contains(indexPath.row) else { return }
        keywords.remove(at: indexPath.row)
        NagramSettings.shared.wygramKeywordFilters = keywords
        self.tableView.reloadData()
    }
}
