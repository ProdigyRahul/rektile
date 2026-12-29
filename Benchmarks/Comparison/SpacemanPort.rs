//! Sends a fixed table of actions the way a delivered hotkey does.
use super::*;

pub struct Port {
    actions: Sender<Action>,
    workspace: bool,
}

impl Port {
    #[must_use]
    pub fn new(agent: &PreparedAgent, mode: &str) -> Self {
        Self {
            actions: agent.actions_sender.clone(),
            workspace: mode == "workspace",
        }
    }

    /// Whether `index` names an action and the agent took it.
    #[must_use]
    pub fn send(&self, index: usize) -> bool {
        let (one, two) = (WorkspaceId::ONE, WorkspaceId::TWO);
        // The driver alternates rows and columns, so flipping the root split always lands
        // on the requested one.
        let table: &[WorkerAction] = if self.workspace {
            &[
                WorkerAction::MoveFocused(two),
                WorkerAction::SwitchWorkspace(two),
                WorkerAction::MoveFocusedFollow(one),
                WorkerAction::MoveFocusedFollow(two),
                WorkerAction::WorkspaceBackAndForth,
                WorkerAction::WorkspaceBackAndForth,
                WorkerAction::MoveFocusedFollow(one),
            ]
        } else {
            &[WorkerAction::ToggleLayout, WorkerAction::ToggleLayout]
        };
        table
            .get(index)
            .is_some_and(|action| self.actions.send(Action::Worker(action.clone())).is_ok())
    }
}
