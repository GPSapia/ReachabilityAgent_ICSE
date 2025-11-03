class Task:
    def __init__(self, name, number=None):
        self.name = name
        self.number = number
        self.subtasks = []
        self.is_closed = False

    def add_subtask(self, subtask):
        if self.is_closed:
            raise ValueError("Cannot add a subtask to a closed task.")
        self.subtasks.append(subtask)

    def close(self):
        self.is_closed = True
        for subtask in self.subtasks:
            subtask.close()

    def find_task_by_number(self, number):
        if self.number == number:
            return self
        for subtask in self.subtasks:
            found = subtask.find_task_by_number(number)
            if found:
                return found
        return None

    def contains_task_number(self, number):
        if self.number == number:
            return True
        for subtask in self.subtasks:
            if subtask.contains_task_number(number):
                return True
        return False

    def remove_closed_subtasks(self):
        self.subtasks = [subtask for subtask in self.subtasks if not subtask.is_closed]
        for subtask in self.subtasks:
            subtask.remove_closed_subtasks()

    def __repr__(self, level=0):
        task_number = f"{self.number} " if self.number else ""
        result = "  " * level + ("[Closed] " if self.is_closed else "[Open] ") + task_number + self.name + "\n"
        for subtask in self.subtasks:
            result += subtask.__repr__(level + 1)
        return result


class TaskManager:
    def __init__(self):
        self.tasks = []
        self.current_task = None  # Tracks the current task by number

    def _compute_number(self, parent_task=None):
        """Compute the number for a new task based on its parent."""
        if parent_task is None:  # Main task
            return f"{len(self.tasks) + 1}"
        else:  # Subtask
            return f"{parent_task.number}.{len(parent_task.subtasks) + 1}"

    def add_task(self, task_name):
        number = self._compute_number()
        task = Task(task_name, number)
        self.tasks.append(task)
        return "success"

    def add_subtask(self, parent_number, subtask_name):
        parent_task = self.find_task_by_number(parent_number)
        if not parent_task:
            return f"Task with number {task_number} not found."
        number = self._compute_number(parent_task)
        subtask = Task(subtask_name, number)
        parent_task.add_subtask(subtask)
        return "success"

    def close_task(self, task_number):
        task = self.find_task_by_number(task_number)
        if not task:
            return f"Task with number {task_number} not found."
        if task_number == self.current_task or task.contains_task_number(self.current_task):
            self.current_task = None  # Clear current task if it's being closed or contained in a closed task
        task.close()
        # Remove closed tasks and their subtasks recursively
        self.tasks = [t for t in self.tasks if not t.is_closed]
        for task in self.tasks:
            task.remove_closed_subtasks()
        return "success"

    def find_task_by_number(self, number):
        for task in self.tasks:
            found = task.find_task_by_number(number)
            if found:
                return found
        return None

    def set_current_task(self, task_number):
        task = self.find_task_by_number(task_number)
        if not task:
            return f"Task with number {task_number} not found."
        self.current_task = task_number
        return "success"

    def get_current_task(self):
        return self.current_task

    def __repr__(self):
        result = ""
        for task in self.tasks:
            result += task.__repr__(1)
        result += f"\nCurrent Task: {self.current_task or 'None'}\n"
        return result