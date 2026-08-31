from typing import Dict, Set, Any
from fastapi import WebSocket
import json
import logging

logger = logging.getLogger(__name__)

class ProjectConnectionManager:
    def __init__(self):
        # Maps project_id (int) -> Set of active WebSocket connections
        self.active_rooms: Dict[int, Set[WebSocket]] = {}

    def register(self, project_id: int, websocket: WebSocket):
        if project_id not in self.active_rooms:
            self.active_rooms[project_id] = set()
        self.active_rooms[project_id].add(websocket)
        logger.info(f"WebSocket client registered in project room {project_id}. Total: {len(self.active_rooms[project_id])}")

    async def connect(self, project_id: int, websocket: WebSocket):
        """Register without double-accepting."""
        self.register(project_id, websocket)

    def disconnect(self, project_id: int, websocket: WebSocket):
        if project_id in self.active_rooms:
            self.active_rooms[project_id].discard(websocket)
            if not self.active_rooms[project_id]:
                del self.active_rooms[project_id]
            logger.info(f"WebSocket client disconnected from project room {project_id}.")

    async def broadcast_to_project(self, project_id: int, data: Dict[str, Any], exclude_socket: WebSocket = None):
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
                logger.warning(f"Error sending message to socket in project {project_id}: {e}")
                dead_sockets.add(connection)
        
        for dead in dead_sockets:
            self.disconnect(project_id, dead)

project_ws_manager = ProjectConnectionManager()

