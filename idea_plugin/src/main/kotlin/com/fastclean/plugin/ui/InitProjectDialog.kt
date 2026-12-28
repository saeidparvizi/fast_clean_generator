package com.fastclean.plugin.ui

import com.fastclean.plugin.generator.StackSelection
import com.intellij.openapi.project.Project
import com.intellij.openapi.ui.ComboBox
import com.intellij.openapi.ui.DialogWrapper
import com.intellij.ui.components.JBLabel
import java.awt.GridBagConstraints
import java.awt.GridBagLayout
import java.awt.Insets
import javax.swing.JComponent
import javax.swing.JPanel

/**
 * Dialog allowing developers to initialize Clean Architecture (`fcg init`)
 * with their chosen state-management stack and compatible HTTP client.
 */
class InitProjectDialog(project: Project?) : DialogWrapper(project) {
    private val stackOptions = arrayOf(
        StackSelection.GETX,
        StackSelection.BLOC,
        StackSelection.CUBIT,
        StackSelection.RIVERPOD
    )
    private val stackCombo = ComboBox(stackOptions)
    private val httpCombo = ComboBox(arrayOf("Dio", "GetConnect"))

    init {
        title = "Initialize Clean Architecture (fcg init)"
        stackCombo.selectedItem = StackSelection.GETX
        httpCombo.selectedItem = "GetConnect"
        stackCombo.addActionListener { syncHttpAvailability() }
        syncHttpAvailability()
        init()
    }

    private fun syncHttpAvailability() {
        val isGetx = getSelectedStack() == StackSelection.GETX
        if (!isGetx) {
            httpCombo.selectedItem = "Dio"
            httpCombo.isEnabled = false
        } else {
            httpCombo.isEnabled = true
        }
    }

    override fun createCenterPanel(): JComponent {
        val panel = JPanel(GridBagLayout())
        val gbc = GridBagConstraints()
        gbc.fill = GridBagConstraints.HORIZONTAL
        gbc.insets = Insets(6, 6, 6, 6)

        gbc.gridx = 0; gbc.gridy = 0
        panel.add(JBLabel("State Management:"), gbc)
        gbc.gridx = 1
        panel.add(stackCombo, gbc)

        gbc.gridx = 0; gbc.gridy = 1
        panel.add(JBLabel("HTTP Client:"), gbc)
        gbc.gridx = 1
        panel.add(httpCombo, gbc)

        gbc.gridx = 0; gbc.gridy = 2; gbc.gridwidth = 2
        panel.add(
            JBLabel("Note: GetConnect is only available with GetX; BLoC, Cubit, and Riverpod use Dio + GoRouter."),
            gbc
        )
        return panel
    }

    fun getSelectedStack(): StackSelection =
        stackCombo.selectedItem as? StackSelection ?: StackSelection.GETX

    fun getSelectedHttpClient(): String =
        if (getSelectedStack() == StackSelection.GETX && httpCombo.selectedItem == "GetConnect") "get" else "dio"
}
