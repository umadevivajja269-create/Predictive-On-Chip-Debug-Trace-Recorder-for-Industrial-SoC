## Simulation Results

The SystemVerilog design was simulated using EDA Playground to verify its monitoring, alert generation, collision detection, and trace recording functionality.

### 1. Simulation Waveform
Shows the input torque values and corresponding output signals during simulation.


### 2. Predictive Alert
Shows the predictive warning generated when the torque increase exceeds the configured slope threshold or reaches the warning threshold.


### 3. Collision Detection
Shows the collision alert when the input torque exceeds the configured torque limit.



### 4. Post-Collision Trace Capture
Shows the torque samples recorded after collision detection using the circular trace buffer.


### 5. Trace Freeze
Shows the final captured trace data after the configured 11 post-collision samples have been recorded. Further recording is stopped.
