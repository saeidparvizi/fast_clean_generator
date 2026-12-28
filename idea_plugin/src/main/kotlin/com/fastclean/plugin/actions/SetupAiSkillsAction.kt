package com.fastclean.plugin.actions

import com.fastclean.plugin.generator.CliInvoker
import com.intellij.openapi.actionSystem.ActionUpdateThread
import com.intellij.openapi.actionSystem.AnActionEvent
import com.intellij.openapi.project.DumbAwareAction

/**
 * One-click action that invokes `fcg ai-init --target=all --json-output`
 * to install Agent Skill (`SKILL.md`), Cursor rules, `AGENTS.md`, and Copilot instructions.
 */
class SetupAiSkillsAction : DumbAwareAction() {
    override fun getActionUpdateThread(): ActionUpdateThread = ActionUpdateThread.BGT

    override fun actionPerformed(e: AnActionEvent) {
        val project = e.project ?: return
        CliInvoker(project).setupAiSkills(targets = listOf("all"), force = false)
    }
}
