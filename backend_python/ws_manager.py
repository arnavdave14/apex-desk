from typing import Dict, Set, Any
from fastapi import WebSocket
import json
import logging

logger = logging.getLogger(__name__)

class ProjectConnectionManager:
    def __init__(self):
        # Maps project_id (int) -> Set of active WebSocket connections
        self.active_rooms: Dict[int, Set[WebSocket]] = {}
        # Maps WebSocket -> dict with user metadata: {"project_id": int, "user_id": int, "employee_id": str, "user_name": str}
        self.socket_users: Dict[WebSocket, Dict[str, Any]] = {}

    def register(
        self,
        project_id: int,
        websocket: WebSocket,
        user_id: int = None,
        employee_id: str = None,
        user_name: str = None,
    ):
        if project_id not in self.active_rooms:
            self.active_rooms[project_id] = set()
        self.active_rooms[project_id].add(websocket)
        self.socket_users[websocket] = {
            "project_id": project_id,
            "user_id": user_id,
            "employee_id": (employee_id or "").strip(),
            "user_name": user_name or "User",
        }
        logger.info(
            f"WebSocket client registered in project room {project_id} (user: {user_name}, emp: {employee_id}). Total: {len(self.active_rooms[project_id])}"
        )

    async def connect(self, project_id: int, websocket: WebSocket, **kwargs):
        """Register without double-accepting."""
        self.register(project_id, websocket, **kwargs)

    def disconnect(self, project_id: int, websocket: WebSocket):
        if project_id in self.active_rooms:
            self.active_rooms[project_id].discard(websocket)
            if not self.active_rooms[project_id]:
                del self.active_rooms[project_id]
        self.socket_users.pop(websocket, None)
        logger.info(f"WebSocket client disconnected from project room {project_id}.")

    async def disconnect_member(
        self,
        project_id: int,
        employee_id: str = None,
        user_id: int = None,
    ):
        """
        Disconnects any active WebSocket connection for a specific member from project_id room.
        Used when a member is removed from a project team.
        """
        clean_emp_id = (employee_id or "").strip()
        room_sockets = list(self.active_rooms.get(project_id, set()))
        sockets_to_disconnect = []

        for ws in room_sockets:
            user_info = self.socket_users.get(ws, {})
            matches_emp = clean_emp_id and user_info.get("employee_id") == clean_emp_id
            matches_user = user_id is not None and user_info.get("user_id") == user_id
            if matches_emp or matches_user:
                sockets_to_disconnect.append(ws)

        for ws in sockets_to_disconnect:
            try:
                await ws.send_text(
                    json.dumps({
                        "type": "access_revoked",
                        "project_id": project_id,
                        "message": "Your access to this project chat has been revoked.",
                    })
                )
                await ws.close(code=1008)
            except Exception as e:
                logger.warning(f"Error while closing revoked member socket: {e}")
            finally:
                self.disconnect(project_id, ws)

        # Broadcast member_removed event to remaining room members
        await self.broadcast_to_project(
            project_id,
            {
                "type": "member_removed",
                "project_id": project_id,
                "employee_id": employee_id,
                "user_id": user_id,
            },
        )
        logger.info(
            f"Disconnected removed member (emp: {employee_id}, user: {user_id}) from project {project_id} room."
        )

    async def broadcast_to_project(
        self,
        project_id: int,
        data: Dict[str, Any],
        exclude_socket: WebSocket = None,
    ):
        """Broadcasts a JSON message payload to all active clients in project_id room."""
        if project_id not in self.active_rooms:
            return

        dead_sockets = set()
        for connection in list(self.active_rooms[project_id]):
            if exclude_socket is not None and connection == exclude_socket:
                continue
            try:
                await connection.send_text(json.dumps(data, default=str))
            except Exception as e:
                logger.warning(
                    f"Error sending message to socket in project {project_id}: {e}"
                )
                dead_sockets.add(connection)

        for dead in dead_sockets:
            self.disconnect(project_id, dead)


project_ws_manager = ProjectConnectionManager()


class SyncConnectionManager:
    """Broadcasts lightweight PostgreSQL mutation notifications to all connected clients."""

    def __init__(self):
        self.active_connections: Set[WebSocket] = set()

    async def connect(self, websocket: WebSocket):
        await websocket.accept()
        self.active_connections.add(websocket)

    def disconnect(self, websocket: WebSocket):
        self.active_connections.discard(websocket)

    async def broadcast(self, event: Dict[str, Any]):
        if not self.active_connections:
            return
        payload = json.dumps(event, default=str)
        dead: Set[WebSocket] = set()
        for ws in list(self.active_connections):
            try:
                await ws.send_text(payload)
            except Exception:
                dead.add(ws)
        for ws in dead:
            self.disconnect(ws)


sync_ws_manager = SyncConnectionManager()


