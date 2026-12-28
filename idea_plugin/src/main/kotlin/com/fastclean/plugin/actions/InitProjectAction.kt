package com.fastclean.plugin.actions

import com.fastclean.plugin.generator.CliInvoker
import com.fastclean.plugin.ui.InitProjectDialog
import com.intellij.openapi.actionSystem.ActionUpdateThread
import com.intellij.openapi.actionSystem.AnActionEvent
import com.intellij.openapi.project.DumbAwareAction

/**
 * Action launching [InitProjectDialog] and running `fcg init` with the chosen
 * state-management stack and HTTP client.
 */
class InitProjectAction : DumbAwareAction() {
    override fun getActionUpdateThread(): ActionUpdateThread = ActionUpdateThread.BGT

    override fun actionPerformed(e: AnActionEvent) {
        val project = e.project ?: return
        val dialog = InitProjectDialog(project)
        if (dialog.showAndGet()) {
            val stack = dialog.getSelectedStack()
            val httpClient = dialog.getSelectedHttpClient()
            CliInvoker(project).initProject(
                state = stack.stateArg ?: "getx",
                blocStyle = stack.blocStyleArg,
                httpClient = httpClient
            )
        }
    }
}
