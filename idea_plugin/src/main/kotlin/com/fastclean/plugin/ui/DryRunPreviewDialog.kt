package com.fastclean.plugin.ui

import com.fastclean.plugin.generator.CliJsonResponse
import com.intellij.openapi.project.Project
import com.intellij.openapi.ui.DialogWrapper
import com.intellij.openapi.util.text.StringUtil
import com.intellij.ui.components.JBLabel
import com.intellij.ui.components.JBScrollPane
import com.intellij.ui.treeStructure.Tree
import java.awt.BorderLayout
import java.awt.Dimension
import javax.swing.Action
import javax.swing.JComponent
import javax.swing.JPanel
import javax.swing.tree.DefaultMutableTreeNode
import javax.swing.tree.DefaultTreeModel

/**
 * Displays a read-only hierarchical tree preview of files that `--dry-run`
 * would create, update, or skip without touching disk.
 */
class DryRunPreviewDialog(
    project: Project?,
    private val response: CliJsonResponse
) : DialogWrapper(project) {

    companion object {
        /**
         * Builds the tree root representing planned dry-run file operations.
         */
        fun buildTreeRoot(response: CliJsonResponse): DefaultMutableTreeNode {
            val rootTitle = buildString {
                append("Dry-Run Preview")
                if (!response.feature.isNullOrBlank()) {
                    append(" — ")
                    append(response.feature)
                }
                if (!response.className.isNullOrBlank()) {
                    append(" (")
                    append(response.className)
                    append(")")
                }
            }
            val root = DefaultMutableTreeNode(rootTitle)

            if (response.created.isNotEmpty()) {
                val createGroup = DefaultMutableTreeNode("Create (${response.created.size})")
                insertPathsIntoGroup(createGroup, response.created.sorted())
                root.add(createGroup)
            }

            if (response.updated.isNotEmpty()) {
                val updateGroup = DefaultMutableTreeNode("Update (${response.updated.size})")
                insertPathsIntoGroup(updateGroup, response.updated.sorted())
                root.add(updateGroup)
            }

            if (response.skipped.isNotEmpty()) {
                val skipGroup = DefaultMutableTreeNode("Skip (${response.skipped.size})")
                insertPathsIntoGroup(skipGroup, response.skipped.sorted())
                root.add(skipGroup)
            }

            if (response.warnings.isNotEmpty()) {
                val warningGroup = DefaultMutableTreeNode("Warnings (${response.warnings.size})")
                response.warnings.forEach { warningGroup.add(DefaultMutableTreeNode(it)) }
                root.add(warningGroup)
            }

            if (root.childCount == 0) {
                root.add(DefaultMutableTreeNode("No files would be modified."))
            }

            return root
        }

        private fun insertPathsIntoGroup(groupNode: DefaultMutableTreeNode, paths: List<String>) {
            for (rawPath in paths) {
                val segments = rawPath.replace('\\', '/').split('/').filter { it.isNotEmpty() }
                var current = groupNode
                for (segment in segments) {
                    var existing: DefaultMutableTreeNode? = null
                    for (i in 0 until current.childCount) {
                        val child = current.getChildAt(i) as DefaultMutableTreeNode
                        if (child.userObject == segment) {
                            existing = child
                            break
                        }
                    }
                    if (existing != null) {
                        current = existing
                    } else {
                        val created = DefaultMutableTreeNode(segment)
                        current.add(created)
                        current = created
                    }
                }
            }
        }
    }

    init {
        title = "Dry-Run Preview (No Files Written)"
        setOKButtonText("Close")
        init()
    }

    override fun createActions(): Array<Action> = arrayOf(okAction)

    override fun createCenterPanel(): JComponent {
        val panel = JPanel(BorderLayout(0, 8))
        panel.preferredSize = Dimension(620, 420)

        val summaryText = buildString {
            append("<html><b>Plan:</b> ")
            append("${response.created.size} create, ")
            append("${response.updated.size} update, ")
            append("${response.skipped.size} skip")
            if (response.warnings.isNotEmpty()) {
                append(", ${response.warnings.size} warning(s)")
            }
            if (!response.version.isNullOrBlank()) {
                append(" &nbsp;(CLI v${StringUtil.escapeXmlEntities(response.version)})")
            }
            append("</html>")
        }
        panel.add(JBLabel(summaryText), BorderLayout.NORTH)

        val tree = Tree(DefaultTreeModel(buildTreeRoot(response)))
        tree.isRootVisible = true
        var row = 0
        while (row < tree.rowCount) {
            tree.expandRow(row)
            row++
        }

        panel.add(JBScrollPane(tree), BorderLayout.CENTER)
        return panel
    }
}
