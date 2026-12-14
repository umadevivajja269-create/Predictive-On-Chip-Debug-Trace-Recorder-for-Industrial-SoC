
# Predictive On-Chip Debug Trace Recorder for Industrial SoC

**A SystemVerilog RTL-based predictive torque monitoring and event-triggered debug trace recording system for industrial SoC applications.**

---

## 1. Project Overview

Industrial robots perform operations such as lifting, moving, and handling objects. During these operations, unexpected torque increases or collisions may occur.

When an abnormal event happens, engineers need information about the machine's behavior to understand and investigate the event.

This project presents a **Predictive On-Chip Debug Trace Recorder** implemented using SystemVerilog RTL.

The design monitors incoming torque values, identifies abnormal torque conditions, generates predictive and collision alerts, and records torque samples for later analysis.

It uses a **16-entry circular buffer** to maintain recent torque history and captures the next **11 samples after collision detection**. Once the required samples are recorded, the system freezes the stored data.

The complete design is implemented and verified through simulation using EDA Playground.

## 2. Problem Statement

Consider an industrial robot performing a continuous operation.

During normal operation, torque values change as the robot moves or handles different loads. Sometimes, torque may increase unexpectedly and eventually exceed the configured collision limit.

Knowing only that a collision occurred may not be sufficient for debugging. Engineers also need recorded operating values to investigate what happened.

Some important challenges are:

- Detecting abnormal torque variations during operation.
- Generating warnings when configured abnormal conditions are detected.
- Identifying when torque exceeds the collision limit.
- Maintaining useful torque history with limited memory.
- Recording additional samples after collision detection.
- Preserving captured data for later inspection.

**The main problem addressed by this project is how to monitor torque conditions and preserve useful diagnostic samples using a limited hardware memory structure.**

## 3. Proposed System

To address these challenges, the proposed system uses a hardware-based monitoring and trace recording architecture implemented in SystemVerilog.

The design combines five important functions.

### 3.1 Torque Monitoring

The system continuously receives torque values and compares the current value with the previous torque value.

This helps identify sudden increases in torque during operation.

### 3.2 Predictive Alert Generation

The design checks two conditions:

- Whether the current torque has increased by more than the configured slope threshold.
- Whether the current torque has reached or exceeded the warning threshold.

If either condition is satisfied, a predictive alert is generated.

This provides an early warning indication when configured abnormal conditions are detected.

### 3.3 Collision Detection

The system compares the incoming torque value with the configured torque limit.

When the torque value becomes greater than the limit, a collision alert is generated.

This event also activates the post-collision trace recording process.

### 3.4 Circular Buffer for Efficient Memory Usage

Storing every incoming torque value in continuously expanding memory would require increasing storage capacity.

To address this, the design uses a **16-entry Circular Buffer**.

Think of it as a circular arrangement of 16 memory locations:

- Incoming torque values are stored one by one.
- When the pointer reaches the last memory location, it returns to the first location.
- New samples can overwrite the oldest samples.
- The same 16 memory locations are reused repeatedly.

**Why is this useful?**

It allows the design to maintain recent torque history using a fixed amount of memory instead of continuously requiring additional storage.

### 3.5 Post-Collision Data Capture and Freeze

When collision is detected, the design starts recording the next 11 torque samples.

After the 11th sample is stored:

- The freeze signal becomes active.
- Further memory writes are disabled.
- The final recorded buffer contents are preserved.

**Proposed System Outcome:** The design combines torque monitoring, warning generation, collision detection, circular memory reuse, post-collision data capture, and trace preservation in a single RTL architecture.

## 4. System Block Diagram

The following block diagram illustrates the overall architecture of the proposed Predictive On-Chip Debug Trace Recorder.

It shows how torque input is monitored, how predictive alerts and collision conditions are detected, and how torque samples are stored in the circular trace buffer for post-event analysis.

![System Block Diagram](block_diagram/system_architecture.png)

## 5. Internal Architecture

The design consists of the following functional blocks:

| Functional Block | Purpose |
|---|---|
| Torque Input Monitoring | Receives incoming torque values. |
| Previous Torque Register | Stores the previous torque value for comparison. |
| Predictive Alert Logic | Detects configured abnormal torque conditions. |
| Collision Detection Logic | Compares torque against the collision limit. |
| Circular Trace Buffer | Stores recent torque samples using 16 reusable memory locations. |
| Capture Counter | Tracks the 11 post-collision samples. |
| Freeze Control | Stops further memory writes after capture completion. |

## 6. Design Specifications

| Parameter | Value |
|---|---|
| Hardware Description Language | SystemVerilog |
| Design Methodology | RTL Design |
| Clocking | Positive-edge triggered |
| Torque Input Width | 32 bits |
| Trace Buffer Depth | 16 entries |
| Trace Data Width | 32 bits |
| Slope Threshold | 25 |
| Warning Threshold | 150 |
| Collision Condition | Torque input > Torque limit |
| Post-Collision Samples | 11 |
| Trace Completion | Automatic freeze |
| Simulation Platform | EDA Playground |

## 7. Step-by-Step Working Principle

### Stage 1: Normal Operation

The system receives torque samples continuously.

For example:

`45, 80, 82, 110, 120, 130, 145, 149...`

Each normal sample is stored in the circular trace buffer.

The previous torque register is updated so that the next incoming value can be compared with it.

### Stage 2: Predictive Warning

The system checks whether the torque increases rapidly or reaches the configured warning threshold.

For example:

- Previous torque = 120
- Current torque = 150
- Increase = 30
- Slope threshold = 25

Since the increase is greater than 25, the predictive alert condition is satisfied.

The warning threshold condition is also evaluated independently.

### Stage 3: Collision Detection

Assume the configured torque limit is 200.

When the incoming torque becomes 205:

`205 > 200`

The collision condition is detected and the collision alert is generated.

This activates the post-collision capture sequence.

**Note:** The collision-triggering sample itself is not stored. The pointer advances, and the following 11 samples are recorded.

### Stage 4: Recording the Next 11 Samples

After collision detection, the next 11 samples are stored.

Example:

`215, 180, 225, 190, 230, 175, 240, 160, 250, 150, 260`

These samples are written into the circular buffer using its existing memory locations.

The pointer wraps around when it reaches the last address.

### Stage 5: Automatic Freeze

After the 11th post-collision sample is recorded:

- The capture process completes.
- The freeze signal becomes active.
- Further memory writes are disabled.
- The final recorded buffer contents remain unchanged.

The captured torque data can then be inspected in the simulation.

## 8. Verification and Testbench

A SystemVerilog testbench is used to apply different torque values and verify the behavior of the design.

The testbench checks the following operations:

1. Normal torque sample recording.
2. Rapid torque increase detection.
3. Predictive warning generation.
4. Collision detection when torque exceeds the configured limit.
5. Circular buffer pointer progression.
6. Memory address wrapping.
7. Recording of 11 post-collision samples.
8. Automatic trace freeze.
9. Preservation of buffer data after freeze.

The simulation results are examined using waveforms and simulator console messages.

## 9. Simulation Results and Visual Evidence

The following screenshots demonstrate the important results obtained during simulation using EDA Playground.

### 9.1 Complete RTL Simulation Waveform

This waveform shows how the design signals change during normal operation, predictive warning generation, collision detection, memory recording, and final trace freeze.

**Important signals:**

- Clock and reset
- Torque input
- Predictive alert
- Collision alert
- Memory pointer
- Freeze completion

![Complete RTL Simulation Waveform](simulation_results/waveform.png.png)

### 9.2 Predictive Alert Generation

The following simulation outputs demonstrate predictive alert behavior under different torque conditions.

**Predictive Alert - Scenario 1**

![Predictive Alert Scenario 1](simulation_results/Predict_Alert_1.png)

**Predictive Alert - Scenario 2**

![Predictive Alert Scenario 2](simulation_results/Predict_alert_2.png)

### 9.3 Warning Threshold Detection

This result demonstrates the warning condition when the monitored torque reaches or exceeds the configured warning threshold.

![Threshold Exceeded](simulation_results/threshold_exceesed.png)

### 9.4 Collision Detection Alert

When the input torque exceeds the configured torque limit, the design generates a collision alert and initiates post-collision trace capture.

![Collision Alert](simulation_results/Collision_Alert.png)

### 9.5 Post-Collision Recorded Trace Data

This result shows the recorded torque samples stored in the circular trace buffer after collision detection.

The next 11 samples are captured using the existing memory locations.

![Recorded Trace Data](simulation_results/Forensic_Data.png)

### 9.6 Final Frozen Memory Data

After all 11 post-collision samples are recorded, the freeze signal becomes active.

The final memory contents are inspected to verify that the recorded data is preserved and further writes are prevented.

![Trace Freeze](simulation_results/Trace%20Freeze.png)

## 10. Advantages

- **Early Warning Indication:** Identifies configured abnormal torque conditions before the collision threshold is necessarily reached.
- **Collision Detection:** Detects when the torque input exceeds the configured torque limit.
- **Efficient Memory Usage:** Reuses 16 fixed memory locations through circular buffering instead of continuously expanding storage.
- **Recent Data Availability:** Maintains recent torque history during normal operation.
- **Post-Collision Recording:** Captures the next 11 torque samples after collision detection.
- **Data Preservation:** Freezes the buffer after the required samples are captured.
- **Hardware-Oriented Design:** Implements monitoring and recording operations using SystemVerilog RTL.
- **Simulation Verification:** Allows internal signal behavior and recorded data to be examined through waveforms and console output.

## 11. Key Technical Contributions

This project demonstrates the integration of:

1. Previous-sample-based torque monitoring.
2. Slope-based and threshold-based predictive warning conditions.
3. Torque-limit-based collision detection.
4. Fixed-depth circular buffer architecture.
5. Event-triggered post-collision recording.
6. Controlled trace freeze mechanism.
7. SystemVerilog-based RTL verification.

## 12. Future Scope and Advanced Enhancements

The current design can be extended into a more intelligent and scalable SoC monitoring platform.

### 12.1 AI/ML-Based Predictive Monitoring

- Integrate lightweight machine learning algorithms to identify abnormal operating patterns.
- Analyze historical data to recognize potential failure patterns.
- Improve predictive monitoring through pattern-based analysis.

### 12.2 Multi-Parameter Monitoring

- Extend monitoring beyond torque measurements.
- Integrate temperature, voltage, current, and other operating parameters.
- Correlate multiple parameters to identify abnormal system behavior.

### 12.3 Adaptive Threshold Management

- Introduce dynamically configurable monitoring thresholds.
- Adjust threshold values according to operating conditions.
- Improve monitoring flexibility under different workloads.

### 12.4 Multi-Core Synchronization

- Extend the architecture to support multiple processing cores.
- Synchronize event-triggered trace capture across different cores.
- Explore coordinated debugging in high-performance Multi-Processor SoCs (MPSoCs).

### 12.5 Advanced Trace Compression

- Explore hardware-friendly data compression techniques.
- Reduce the storage required for recorded diagnostic data.
- Store more trace information within a limited memory capacity.

### 12.6 Secure Trace Data

- Introduce hardware-level encryption for sensitive diagnostic information.
- Protect recorded data during debugging and transfer.
- Explore secure access control for debug interfaces.

### 12.7 IoT and Cloud Integration

- Connect the monitoring platform with IoT-based monitoring systems.
- Enable remote access to diagnostic information through cloud connectivity.
- Explore centralized monitoring of multiple industrial systems.

### 12.8 Mobile and Remote Notifications

- Develop external monitoring interfaces for displaying system alerts.
- Explore mobile application notifications and remote alert delivery.
- Provide engineers with convenient access to diagnostic information.

### 12.9 Full SoC-Level Monitoring

- Expand monitoring to CPU, memory, bus interfaces, and other internal SoC components.
- Capture multiple internal diagnostic signals.
- Develop a more comprehensive on-chip debugging architecture.

### Long-Term Vision

The system can evolve from a torque-based trace recorder into an intelligent SoC monitoring platform by combining predictive analytics, multi-parameter monitoring, secure trace storage, and connected diagnostic capabilities.

## 13. Technologies and Tools

| Category | Technology |
|---|---|
| Hardware Description Language | SystemVerilog |
| Design Methodology | RTL Design |
| Simulation Platform | EDA Playground |
| Verification | SystemVerilog Testbench |
| Result Analysis | Simulation Waveforms and Console Output |

## 14. Project Information

**Project Title:** Predictive On-Chip Debug Trace Recorder for Industrial SoC

**Project Domain:** VLSI Design / Digital Design / SystemVerilog

**Implementation Type:** Simulation-Based RTL Prototype

**Primary Objective:** To demonstrate predictive torque monitoring and event-triggered diagnostic data recording using a structured SystemVerilog RTL architecture.

---
## 15. Conclusion

This project demonstrates a SystemVerilog-based Predictive On-Chip Debug Trace Recorder designed to monitor torque conditions and preserve important diagnostic data during abnormal events.

The design combines slope-based predictive warning, threshold-based monitoring, collision detection, a 16-entry circular trace buffer, and event-triggered recording of 11 post-collision samples.

The circular buffer makes efficient use of fixed memory locations by reusing storage, while the automatic freeze mechanism preserves the captured data after the required samples have been recorded.

Through EDA Playground simulation and SystemVerilog testbench verification, the project demonstrates how hardware-based monitoring and trace recording can support debugging and analysis of abnormal operating conditions in industrial SoC applications.

**Overall, this project provides a foundation for developing more advanced on-chip monitoring and diagnostic architectures with future enhancements such as multi-parameter monitoring, adaptive thresholds, secure trace storage, and intelligent predictive analysis.**

### Author's Note

This project is developed as an RTL simulation prototype to explore hardware-based monitoring, collision detection, circular memory management, and event-triggered diagnostic trace recording for industrial SoC applications.

The demonstrated functionality is verified through simulation. Physical industrial deployment, hardware integration, and measured power or area optimization are outside the scope of the current implementation.
